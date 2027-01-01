# AudioEngine (`Sources/AudioEngine/`)

Plays the song, the metronome, takes, the rig and what plays along through
`AVAudioEngine`, and hears the tuner's input; the Metronome module's click
hand-off goes with it. Each player is a `@MainActor` class owning an
engine, what its audio thread touches in a private `…Shared` object.
Breaking a rule here is a glitch or a dropout under someone's hands, or a
crash, and few of them can be tested (*Tests*).

## Which code runs where

- **The render thread** runs each `AVAudioSourceNode` render block (a
  `…Shared` object's `renderBlock()`) and everything it calls; **the input
  thread**, real time too, each `AVAudioSinkNode` receiver. Follow the
  calls from those blocks: all of it is under *On the render and input
  threads, never*.
- **Tap blocks** (`installAudioTap`, `AudioTap`) run off the real-time
  threads, each handed a copy macOS 27 allocates. A bus takes one tap: a
  second reader reads what that tap publishes, or taps another node.
- **Everything else is the main actor's**: starting, stopping and rewiring
  an engine too.
- **A block the system calls on a thread of its own** (a render or
  receiver block, Core Audio's listener, the speech synthesizer's buffer
  callback, a player node's completion handler) **is made in a
  `nonisolated` function and handed over**, never written where it's
  handed over. None is `@Sendable`, so a closure takes the isolation of
  where it's written: in a main-actor method, as an imported API's
  argument, it checks on every call that it runs on the main actor,
  aborting the app off the main thread; made there and handed back, it
  runs main-actor code off the main actor. Tap and `NotificationCenter`
  closures are `@Sendable` and need no maker. SwiftLint holds part of
  this (`audio_block_written_inline`, `audio_block_maker_isolated`; their
  comment in `.swiftlint.yml` names what they miss), review the rest: no
  test catches it but for the song's and the tone's blocks, which
  `RenderThreadTests` and `ToneRenderThreadTests` render off the main
  actor.
- **A device change is heard off the main actor and acted on there**
  (`DeviceChangeObserver`). A player that plays sound listens, stops and
  says so, as `RigPlayer` does (`stoppedByDeviceChange`), and never starts
  again by itself: through the Mac's own microphone and speakers the
  guitar would howl. The song's, the metronome's, the backing loop's and
  the reference tone's don't yet, and say they play unheard (#532).

## On the render and input threads, never

- **Wait for a lock.** They take shared state with
  `Mutex.withLockIfAvailable` only: a busy lock means carry on with what
  they had (`lastControl`), or publish next block. The main actor's
  `withLock` holds a lock only to copy a value in or out.
- **Allocate.** Every buffer is made in an initializer. Call the pointer
  and closure forms (`Transport.advance(by:read:rest:)`,
  `StemMixer.accumulate`,
  `TimeStretcher.process(input:inputFrames:output:outputFrames:)`), never
  the array conveniences beside them, which allocate.
- **Free.** Dropping an object's last reference frees it on the thread
  that drops it, so the main actor always holds one longer:
  - an object handed over once is never replaced (`BeatList`,
    `SpokenWords`);
  - one that is replaced is kept until the audio side has moved past it
    (`Handoff<Value>`, or a generation it publishes: `takenGeneration`,
    `heldFrom`);
  - a value copied every block holds nothing on the heap, so a field added
    to `PlaybackControl`, `MetronomeSettings`, `LooperControl` or
    `ClickPlayedOn` is a number, a `Bool` or a plain enum (`_isPOD` tests
    hold the first two, `BitwiseCopyable` the last);
  - the metronome's `ClickTrack` is made anew on the render thread at each
    start (`MetronomeShared.take`), so a field added to it starts with
    nothing on the heap and holds only what `MetronomeShared` keeps for
    the player's life.

  Thread Sanitizer doesn't see such a free, as the release is atomic; a
  debug build asserts it only for the tone's samples (`RenderThreadMark`).
- **Touch the main actor's objects**: no `@Observable` model, nothing
  `@MainActor`; what they need crosses as *How state crosses* says.
- **Do I/O, log, or schedule work**: no files, `print`, `Logger`, `Task`,
  `await` or dispatch. The only Objective-C message sent there is
  `AVAudioTime.seconds(forHostTime:)`; add no others.

## One click at a time

Two clicks are never heard at once: the song's own, on its found beats,
and the metronome would fight. They play in different engines, so no
audio thread can keep the rule; the main actor keeps it in one place, the
Metronome module's `ClickHandOff`, carried out by `ClickOwners`.

- Every path that turns a click on or off or holds it, a song's own
  included, goes through the hand-off (the app's `Click`), never around it.
- Play hands over in its own call (`ClickHandOff.songStartedPlaying()`),
  just before the song is set playing and once a run's recording has
  started, so a Record or a run that fails changes no click. Never from a
  view's `onChange`: a turn late, the metronome is heard into the song.
- Every click to hold is held before any is let go, and the metronome's
  model holds them again only once its player has taken a change up, so
  no block hears two.
- `ClickHandOffSequenceTests` and `ClickOwnersTwoWindowsTests` check every
  sequence of events for two clicks heard; a new event or path joins them.

## How state crosses

- **Main actor to the audio threads: one value, try-locked.** A player's
  control (`PlaybackControl`, `MetronomeControl`, `LooperControl`) is a
  stored property whose `didSet` copies it whole into a `Mutex`; the audio
  thread takes it at a block's start. Fields that must change together
  change in one assignment (`PracticePlayer.play(fromSeconds:countingIn:)`
  sets the seek, `isPlaying` and `isClickPlayedOn`). Something to do once
  travels as a number that only grows (a seek's `generation`,
  `passesGeneration`, the looper's `record`, `undo` and `clear`); the
  audio side acts when it differs from the one it applied last, so the
  same control can be handed over every block.
- **What must happen before the engine runs again is told, not
  observed**: a model observing it sees it a turn late, after the engine
  ran again. `RigPlayer.stop()` tells its looper (`rigStopped()`) through
  a count its first block after takes up before capturing or rendering.
  A restart only to rewire (`attach`, `captureLooper`) doesn't tell it, by
  design: the person didn't stop the rig, so nothing recorded is cut.
- **Audio threads to the main actor: atomics.** A reading drawn on its
  own is `.relaxed` (a beat, a level). Where the reader goes on to read
  what was written before it, the store is `.releasing` and the load
  `.acquiring` (`takenUp`, `takenGeneration`, `firstHost`). A change the
  audio thread answers reads as pending until it is acknowledged
  (`takenUp`, stored once a playhead after it is out), so the main actor
  never reads state from before it.
- **States that exclude each other cross as one value in one atomic**,
  never as separate flags (`PublishedHalt`, `TakenUp`,
  `MetronomeShared.countIn(of:countingIn:)`).
- **Larger readings: try-locked the other way**, published with
  `withLockIfAvailable` and read with `withLock` (`PlayheadStamp`,
  `PublishedAnchor`).
- **What the main actor shows of the sound is what the audio side reports
  heard**, a listener's latency behind (`isClickPlayedOnHeard`,
  `countInBeatHeard`), never guessed from where the song stands.

## Wiring an engine

- **Only the calls that throw**: `connectNode`, `installAudioTap`,
  `playAudio()`, `playAudio(at:)`. Those they replace raise an Objective-C
  exception, which stops the app; macOS 27 deprecates them, so CI, where
  warnings are errors, refuses them.
- **Every reader of the input hears the input the person chose**
  (`PreferencesModel.guitarInput`, an `InputChannel`), read through
  `HeardInput`, never the first channel alone: a guitar in an interface's
  input 2 would be silent.
- **Each player maps every engine error to its `Failure`**, whose cases
  are what its caller acts on (`noOutput`, `noInput`).
- **A player never says it plays while something isn't heard**: one whose
  engine refused a change stops, and is rewired whole as it next starts
  (`RigPlayer.rewire`).
- **An initializer that can't throw connects nothing**; its first start
  does (`connectToMainMixerIfUnconnected`).
- **A new player takes two seams**: a `package init(engine:)`, so a unit
  test runs it in manual rendering mode and makes it refuse (a node of its
  taken out, or its bus tapped first: `RigPlayerRefusalTests`); and, if
  the app makes it, a form that plays nothing (`silent:`,
  `output: .offline`) for UI tests and previews. A failure the app says is
  checked under UI test through a hook that makes the player fail
  (`UITestLibrary.soundUnavailable`); a path only a device reaches, by ear.

## Takes on disk

A take is the person's own: kept for whoever practiced as it was
recorded, never listed, played, changed or sent for anyone else.

- **`TakeFiles` is the only reader and writer of takes' sounds**, and
  every read, change and delete names the person (`recordedBy:`); only
  Move to Trash counts everyone's, and lists none.
- **A take's sound is written before its row, and goes before it**, so no
  row outlives its sound but one whose sound went outside the app (the
  Journal module's `TakeRows` and `TakeDeletion`).
- **Every save off the main actor goes through `TakeSaves`**, so Quit and
  a person's removal wait for it.
- **Something new about a take** (a name, a mark) goes in its row,
  `TakeRecord`, through the journal, never in a file beside its sound.

## Tests

- **Render offline, on the test's thread**: a player given an engine in
  manual rendering mode runs its real render block through
  `renderOffline(frames:)`, deterministic to the sample (`RigLooper` with
  the host times a device would give). A sink can't run offline, so a
  test hands `TakeRecorder(engine:)`'s receiver a block on a thread of its
  own and reads back what it recorded.
- **No test opens the speakers or an input** (`.speakers`, `RigPlayer()`,
  `LiveInput(channel:)`): CI has none. A device change is posted by the
  test, as the engine would post it (`DeviceChangeObserverTests`).
- **Under UI test there is no engine**: `LooperModel` renders a
  `LoopTrack` itself, taking up the rig's stops as `LooperShared` does, so
  only `RigLooperTests` checks `RigLooper`'s own blocks.
- **A test can't check the rules above.** Nothing counts allocations or
  lock waits, so "never allocates" holds by construction and review; only
  the tone's frees are asserted (*Free*). The other players' blocks run on
  the test's thread, so no test sees a race of theirs. Offline there is no
  output latency or host time (no take anchor), and a recording records
  silence. Tests that cross threads: the package's `CLAUDE.md`, *Tests*.

## Explicit state machines

Each playback mode is a declared `enum` (root `CLAUDE.md`); ARCHITECTURE.md's
table lists this module's and the Metronome's, with their tests.
