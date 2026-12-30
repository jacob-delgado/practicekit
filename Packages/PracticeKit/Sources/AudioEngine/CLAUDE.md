# AudioEngine (`Sources/AudioEngine/`)

Plays the song, the metronome, the takes, the guitar and what plays
along through `AVAudioEngine`, and hears the tuner's input. Each player
is a `@MainActor` class that owns an engine: `PracticePlayer` (the
song), `MetronomePlayer` (the click), `RigPlayer` (the guitar through
the rig), `BackingPlayer` (a loop to play along with: a drone, a groove
or the scale step's chords), `ReferenceTone` (a plucked note or chord:
the tuner's reference, Learn, the Quiz's ear questions, the chord step)
and `LiveInput` (the tuner's input). `PracticePlayer`,
`MetronomePlayer` and `ReferenceTone` render on the render thread,
through a private `…Shared` object it holds; `RigPlayer` plays the
input through Apple's effect units, its meter's level kept in a
`LevelMeter` its tap holds; the other two play a buffer on an
`AVAudioPlayerNode` or tap the input. `RigLooper` owns no engine: it
plays inside the rig's, through its `LooperShared`. `TakeRecorder`
borrows `PracticePlayer`'s engine and hands its capture to the input
thread through `Handoff<Capture>`.
The playback state at the grain views show it lives here too, beside
`LoopMarker` and `MixSettings`, so its unit tests reach it: `SongPlace`
(the clock's whole seconds, the section playing, its rig and the lyric
line), `MixerStrips` (each stem's strip, told apart), and in
`Sections/` `ShownSections` (the suggested sections on the click's bars
as they are now, worked out from their edges as found, so a bar changed
and changed back shows each where it was) and `SectionBands` (where the
strip draws each section's band and name).
These rules are the ones the code follows; breaking one is a glitch or a
dropout under someone's hands, or a crash. The package's `CLAUDE.md` still
applies.

## Which code runs where

- **The render thread** runs each `AVAudioSourceNode` render block:
  `RenderShared.renderBlock()` (the song, through `PracticeRenderer`),
  `MetronomeShared.renderBlock()` (`ClickTrack`),
  `LooperShared.renderBlock()` (`LoopTrack`) and
  `ToneShared.renderBlock()` (`ToneVoices`), and all they call:
  `Transport.advance(by:read:rest:)`, `StemMixer.accumulate`,
  `TimeStretcher.process`, `SongClick`, `ClickPlayedOn`, `CountInVoice`,
  `TakeVoice`, `BandFocus`, `HeardTimeline`.
- **The input thread**, real time too, runs each `AVAudioSinkNode`
  receiver: `TakeRecorder`'s (`Capture.take`) and the looper's dry capture
  (`LooperShared.receiverBlock(of:)`), each through
  `UnsafeMutableAudioBufferListPointer.heard(_:frames:)`.
- **Tap blocks** (`installAudioTap`) are delivered off the real-time
  threads, as `@Sendable` closures (`AudioTap`) handed a read-only
  buffer, read through `withHeard(_:_:)`. macOS 27 hands each block
  over as a copy it allocates (`AVReadOnlyAudioPCMBuffer(copying:)`),
  so a tap is never free, though nothing drops out for it. `LiveInput`'s
  copies each block into an `Array` for the tuner, as its comment says.
  The rig's meter (`LevelMeter.tap(of:)`) and the looper's wet capture
  (`LooperShared.tapBlock(of:)`) add no allocation or lock of their own:
  the capture feeds the render thread through a `SampleRing`. A bus
  takes one tap: a second reader of a bus already tapped (the rig's
  input has the meter, its last unit the looper's wet capture) reads
  what that tap publishes, or taps another node.
- **Everything else** is the main actor's, including starting, stopping
  and rewiring an engine.
- **A block the system calls on a thread of its own is made outside any
  actor**: a render or receiver block, Core Audio's listener
  (`DefaultInputObserver`'s `handler`), the speech synthesizer's buffer
  callback, a player node's completion handler. It is made in a
  `nonisolated` function (`TakeRecorder.receiver(_:)`, each `…Shared`
  object's `renderBlock()` and `receiverBlock(of:)`,
  `DefaultInputObserver.handler`, `SpokenCount.collecting(into:at:)`) and
  handed over, never written where it's handed over. The render and receiver block
  types are `NS_SWIFT_NONSENDABLE`, and Core Audio's listener block
  carries no Sendable mark, so a closure of one takes the isolation of
  where it's written. One written in a main-actor method as an imported
  API's argument is checked on every call to run on the main actor, and
  off the main thread that check aborts the app, as Record's first input
  block would have (#579). One made in a main-actor method and handed
  back isn't checked, but runs as main-actor code off the main actor.
  The SDK marks a player node's completion handlers
  (`AVAudioNodeCompletionHandler`, `AVAudioPlayerNodeCompletionHandler`)
  `NS_SWIFT_SENDING`, not Sendable, and says they arrive, in general, on
  a thread other than the main one; no player uses one yet. A tap's
  closure and a `NotificationCenter` block (`DeviceChangeObserver`'s) are
  `@Sendable`, so nonisolated wherever they're written, and need no
  maker, though `LiveInput.tap` and the observer's `handler` have one.
- **SwiftLint holds part of that rule, review the rest.**
  `audio_block_written_inline` refuses a render or receiver block
  written as its node's argument, into a typed local or property, or
  cast to a block type, and `audio_block_maker_isolated` a function or
  computed property returning one that isn't `nonisolated`. Neither sees
  a block put in an untyped local or a property declared elsewhere
  first, a completion handler, an observer's or the synthesizer's
  callback, or the shapes the rules' comment in `.swiftlint.yml` names.
  No test can reach the block a sink holds: a sink doesn't run in
  manual rendering mode. A source's block runs on the thread that calls
  `renderOffline`, and the players are main-actor types, so in most
  tests that is the main actor, where the check passes. The song's runs
  on a thread of its own in `RenderThreadTests`, and the tone's in
  `ToneRenderThreadTests`, which a block of the main actor's would
  abort.
- **A device change is heard off the main actor and acted on there.**
  As the sound devices change under an engine (an audio interface
  plugged in or out), it stops itself and posts
  `AVAudioEngineConfigurationChange` on an internal queue of its own,
  where starting or tearing it down can deadlock and nothing may wait for
  the main actor. `DeviceChangeObserver` sends it on to its owner in a
  task, on the main actor: `LiveInput`, which the tuner's input starts
  again (`TunerListening.deviceChanged()`), and `RigPlayer`, which stops,
  telling its looper, and says so (`stoppedByDeviceChange`) rather than
  start again by itself, as on the Mac's own microphone and speakers the
  guitar would howl. Connections keep their formats through a change, so
  `RigPlayer` connects anew as it starts at another format. An engine
  that never started, its input having no channels, hears of no change:
  `DefaultInputObserver` listens to Core Audio for the Mac's default
  input changing (`kAudioHardwarePropertyDefaultInputDevice`), on a
  thread of Core Audio's, and sends it on the same way, for `LiveInput`
  to tell while its engine isn't running, and for `MacInput`, the
  app's one reading of the input's name and inputs, to read them again,
  so a Tuner or Play open offers an interface's inputs as it is
  plugged in (`MacInputTests`). It reads them from Core Audio too
  (`SoundDevice`), the source that told of the change: AVFoundation's
  capture devices follow in their own time, and may not list one just
  plugged in yet. An output-only engine stops
  the same way, but only these two listen: the song's, the metronome's,
  the backing loop's and the reference tone's hear no change, so one
  that plays on says it plays while nothing is heard (#532). A new
  player that plays on listens, and stops and says so, as `RigPlayer`
  does, never starting again by itself (#532).

## On the render and input threads, never

- **Wait for a lock.** They take shared state with
  `Mutex.withLockIfAvailable` only. A busy lock means carry on with what
  they had (`lastControl` in each `…Shared`), or publish next block
  (`publishPlayhead` returns false, and `takenUp` waits for it). The
  main actor's `withLock` holds a lock only to copy a value in or out.
- **Allocate.** Every buffer is made in an initializer: `PracticeRenderer`'s
  scratch, `reads` slots and `JumpTail`, `StemBank`, `LoopTrack`'s layers,
  `SampleRing`, `HeardTimeline(capacity:)`, `TakeVoice`'s changes,
  `SongClick`'s pending clicks (the song's own and the one played on).
  Call the pointer and closure forms (`Transport.advance(by:read:rest:)`,
  `TimeStretcher.process(input:inputFrames:output:outputFrames:)`,
  `StemMixer.accumulate`), never the array conveniences beside them, whose
  doc comments say they allocate.
- **Free.** Dropping an object's last reference frees it on the thread
  that drops it, so the main actor always holds one longer:
  - an object handed over once is never replaced (`BeatList`,
    `SpokenWords`: `useBeats(atSeconds:)` and `use(_:)` set them only
    while empty);
  - one that is replaced stays alive until the audio side has moved past
    it: `Handoff<Value>` keeps the value the audio side took last until
    it has taken a later one, however many hand-offs come between its
    callbacks (`TakeRecorder`'s capture), `PracticePlayer.use(_ takes:)`
    keeps each `TakeList` until `takenGeneration` passes it,
    `RigLooper` keeps every groove bar it hands over, and
    `ReferenceTone` keeps every sound it hands over until `heldFrom`
    passes it: the render thread holds a sound in a voice while it
    rings or dies away, and the order it applied last whatever it
    holds, so the copy it took of that order is never the last. A
    debug build checks it: the render block marks its thread while it
    runs (`RenderThreadMark`), and a sound's samples (`ToneSamples`)
    assert in their deinit that the thread isn't marked. Dropping every
    sound kept, on purpose, stopped the tone's tests at once
    (2026-12-30), where the Thread Sanitizer saw nothing: the release
    that frees is atomic, so no race;
  - a value copied every block holds nothing on the heap, so the copy
    retains and releases nothing. `PlaybackControl` and
    `MetronomeSettings` are checked (`_isPOD`, in
    `aControlHoldsNothingOnTheHeap` and `settingsHoldNothingOnTheHeap`),
    and the state the renderer keeps of the click played on
    (`ClickPlayedOn`) is `BitwiseCopyable`, which the compiler checks;
    `LooperControl` is numbers. A field added to one of them is a number,
    a `Bool` or a plain enum;
  - a reference the audio side copies or takes is retained, and
    released when its copy goes, but never freed there, as the main actor
    still holds it (above): copying `HandedTakes` out of its `Mutex`, and
    `Handoff.take()`, both retain;
  - the metronome's `ClickTrack` is made anew on the render thread at
    each start (`MetronomeShared.take`), and neither allocates nor frees
    there only because its `voice` starts as the empty array's shared
    storage and every reference it holds (its `ClickSounds`, its
    `SpokenWords`, the samples of the voice it plays) is kept for the
    player's life by `MetronomeShared`, whose `spoken` is never replaced.
    A field added to it starts with nothing on the heap, and holds only
    what something else keeps.
- **Touch the main actor's objects.** No `@Observable` model and nothing
  `@MainActor`: what the audio side needs crosses as *How state crosses*
  says, and it publishes only through atomics or `withLockIfAvailable`.
- **Do I/O, log, or schedule work.** No files, `print`, `Logger`, `Task`,
  `await` or dispatch. The only Objective-C message sent there is
  `AVAudioTime.seconds(forHostTime:)`, a class method that converts a host
  time (`RenderShared`, `LooperShared.drainCapture`); add no others.

## One click at a time

Two clicks are never heard at once: the song's own, on its found beats,
and the metronome would fight. They play in different engines
(`PracticeRenderer`'s `SongClick` and `ClickPlayedOn`; `MetronomePlayer`'s
`ClickTrack`), so no audio thread sees both, and the rule is kept on the
main actor, in one place:

- `ClickHandOff` (Metronome) decides which click plays, from the song
  beside the click, the metronome and a step's tempo, and returns the
  changes that carry an event out. Every path that turns a click on or off
  goes through it, by the app's `Click`: the bar, ⌘K, the Metronome
  window, the player's click switch, Song Tempo, steps, sounds and Play. A
  song's own click (the app's `SongClickModel`) has no other way in. It is
  turned on or off, played on or stopped, held or let go by a hand-off
  step (`SongClickStep`, which only the Metronome module can make), with
  three exceptions, each named: the level the person sets; the setup saved
  beside the song, read as it opens or read again with Try Again; and the
  song's own events (Play pressed and played, a pause, the click played on
  heard handing over, a move, a speed change, an input that couldn't
  start), which carry the click played on along with the song and at most
  undo what the song's own Play began.
- Play asks it in Play's own call (`ClickHandOff.songStartedPlaying()`,
  through `PlayerModel.onPlaysOnItsBeats`, which `MetronomeModel.open(_:)`
  sets): a metronome running beside a song with found beats stops as the
  song starts, and the song's own click comes in on its beats. It is told
  on the effect side, just before Play sets the song playing and once a
  run's recording has started, so a Record or run that fails changes no
  click. A view's `onChange` would hand over a turn later, the metronome
  heard into the song first. A metronome started beside a song in another
  window is left running (`SongsBeside.takesTheClick(_:)`).
- The hand-off's changes are carried out, and the clicks held, by the
  Metronome module's `ClickOwners` extension, which the app's
  `MetronomeModel` conforms to: it changes one thing at a time
  (`ClickStep`), and the sequence tests run the same extension.
- While the metronome clicks, for the person, a step or a count-in
  (`ClickState.isLeadingIn`), the song's own click is held silent
  (`ClickHandOff.holdsTheSongsOwnClick`, applied by
  `ClickOwners.holdTheClicks()` to every open song's
  `SongClickModel.isHeld`), as set and unsaved, so two are never heard
  whatever starts the metronome. Every click to hold is held before any
  is let go, and the metronome's model holds them again only once its
  player has taken a change up, so no audio block hears two between one
  step and the next. Of two songs' own clicks on at once, in two
  windows, the one that came on last is heard and the other held the
  same way (`OwnClickHeard`), worked out again after every change the
  hand-off makes; Play hears the song that plays, stopping another's
  played on while paused, and the held song's window shows and acts on
  the click heard (`ClickOwners.songHeard(over:)`). While a song plays on its beats in a
  step with a tempo of its own, the metronome is held silent instead
  (`ClickHandOff.holdsTheMetronome`): stopped, and started again from a
  bar's first beat as the song pauses (`PlayerModel.onPaused`).
- A click over a paused song with found beats is the song's own, played on
  in its render callback (`PlaybackControl.isClickPlayedOn`,
  `ClickPlayedOn`). The main actor keeps it as one value, `PlayedOnCount`,
  in the song's click's `SongClickState`, which the control's flag is set
  from and the beat lights count from: played on; handing over after Play,
  where the song stood or with a jump, through the song's wait and over
  its opening until the song's own click takes over, as the player reports
  it (`PracticePlayer.isClickPlayedOnHeard`, read with the position, a
  listener's latency behind), not guessed from where the song stands;
  stopped at Play, held or counted in; or neither. The app's
  `SongClickModel` tells that state each step of the hand-off and each
  event of the song (Play pressed and played, a pause, a move, a speed
  change, an input that couldn't start), and decides nothing itself, so
  `SongClickStateTests` runs the sequence in the app's order. Play clears
  the control's `isClickPlayedOn` in the same assignment as it starts the
  song, and the state moves to handing over:
  `PracticePlayer.play(fromSeconds:countingIn:)` sets the seek,
  `isPlaying` and `isClickPlayedOn` at once, so no block sees one without
  the others. The song waits so its first click lands on the next one
  heard in the same place in a bar (in a bar longer than about 4 seconds,
  the next beat), the wait worked out again each block at the speed then,
  and dropped if the click is silenced, turned off or held, so the song
  never waits on a click no one hears. Play with a jump (into the loop a
  bar early, at the loop's start after its passes, a setlist's song from
  the top) hands over the same way, to the song from where it jumps to; a
  count-in asked for with Play counts the song in itself, and the click
  played on stops. One held silent was never heard, so Play stops it first
  (`SongClickState.playPressed()`): let go as the song starts, it would
  click from where the song paused, and the song wait for it. A count-in's
  beat is reported the same way, for the beat lights
  (`PracticePlayer.countInBeatHeard`, a listener's latency behind, its
  voice kept until the song is heard), so they count a run's count-in, its
  click on or off, as the metronome's lights count its own.
- `ClickHandOffSequenceTests` plays every sequence of events from several
  starts through `ClickOwners`, as the app does, and checks that no two
  clicks are heard after any step of any event, and that the button says
  Stop exactly while one is; `ClickOwnersTwoWindowsTests` does the same
  for two songs' own clicks, a window each.

## How state crosses

- **Main actor to the audio threads: one value, try-locked.** Each player
  keeps its control as a stored property whose `didSet` copies it whole
  into a `Mutex` (`PlaybackControl`, `MetronomeControl`, `LooperControl`);
  the audio thread takes it at the start of a block. Something to do once
  travels as a number that only grows: a seek's `generation`
  (`SeekRequest`), a change of the loop or its times
  (`PlaybackControl.passesGeneration`, counted by the control itself), the
  metronome's start `generation`, the looper's `record`, `undo` and `clear`
  counters. The audio side acts when the number differs from the one it
  applied last, so the same control can be handed over on every block.
- **What must happen before the engine runs again is told, not observed.**
  `RigPlayer.stop()` tells its `RigLooper` once the engine has stopped: it
  stores the Records asked by then (`recordsAskedByStop`, relaxed) and adds
  one to `rigStops`, releasing. That the looper's first block after sees
  the count rests on `engine.start()`, which synchronizes with the audio
  thread it starts, as much as on the release and acquire. The block
  try-locks its control first, then takes the count up, acquiring, before
  capturing or rendering anything, so the layer the stop cut is left out
  before any more is recorded. A model observing the rig would see the
  stop a turn late, after the engine had run again. `attach` and
  `captureLooper` stop and restart the engine to rewire it without
  telling the looper, by design: the rig doesn't stop for the person, so
  nothing recorded is cut; one the engine refuses, or whose restart
  fails, stops, and that stop tells it. `detachLooper` tells the looper
  it takes out, whose clock stops there: Stop Looper keeps its layers,
  and put in again it leaves out the one Stop cut. Taking a stop up also
  takes the clock, which the loop and the drums both read, back to the
  loop's top, and closes every layer to guitar until the next is armed:
  the frames the late capture of a finished layer was open until lie
  ahead of the clock again.
- **Audio threads to the main actor: atomics.** A reading drawn on its own
  is `.relaxed`: the metronome's and looper's `beat`, the metronome's
  `countIn` (the start it played with and whether it counts in, one
  value, for a run not to be marked before it is played), the looper's
  `phase` and `layers`, the input meter's level, `outputLatency` and
  `latencyFrames` the other way. Where the reader goes on to read what was
  written before it, the store is `.releasing` and the load `.acquiring`:
  - `takenUp` holds the latest seek's generation and the latest loop
    change's (`TakenUp`, one `WordPair`), stored after the halt and only
    once a playhead after them is out, so a reader who sees them taken up
    reads this block's halt and position. Until then `PracticePlayer`
    answers from what it asked for: every change the audio thread answers
    by clearing published state reads as pending until acknowledged, so
    `halt` is nil while a seek waits and hides `passesDone` while a loop or
    stop-after change does;
  - `takenGeneration` says which take lists the main actor may let go;
  - `firstHost` (a take's and the looper's capture) says when the first
    sample came, before the samples it places are read.
- **States that exclude each other cross as one value in one atomic**,
  never as separate flags: the halt (`PublishedHalt`: playable, the song's
  end, or the loop's passes done), what is taken up (`TakenUp`), and the
  metronome's count-in with the start it belongs to
  (`MetronomeShared.countIn(of:countingIn:)`).
- **Larger readings: try-locked the other way.** The playhead
  (`PlayheadStamp`) and the take anchor (`PublishedAnchor`) are published
  with `withLockIfAvailable` and read by the main actor with `withLock`.
- **Samples: `SampleRing`.** One writer and one reader, each moving only
  its own index (`written`, `consumed`, released and acquired), so a slot
  has one owner at a time. What doesn't fit is dropped and counted, never
  written over.

## Wiring an engine

Every engine is wired on the main actor with the calls macOS 27 keeps.
`connect`, `installTap`, `play()` and `play(at:)` raised an Objective-C
exception, which stops the app; `connectNode`, `installAudioTap`,
`playAudio()` and `playAudio(at:)` throw instead. `audioUnit` and
`auAudioUnit` never raised; `withAudioUnit` and `withAUAudioUnit`, which
replace them, run their closure before they return, on the caller's
thread, and throw only what it throws. Never the deprecated ones.

Every reader of the input hears the input Settings › General › Guitar
input chose, the person practicing's (`PreferencesModel.guitarInput`, an
`InputChannel`: one input,
read on the last channel a block holds for one past it, or a stereo
pedal's two, inputs 1 and 2): a take (`startRecording(channel:)`), the
tuner (`LiveInput(channel:)`, read at each start, and started again as
Settings changes it: `TunerInput.inputChannelChanged()`), and the rig
(`RigPlayer.listen(on:)`, at each Turn Amp On and as Settings changes
it, which connects the rig anew, at once while it plays). A reader of
the first channel alone hears nothing from a guitar in an interface's
input 2. Each reads a block through `HeardInput`, which folds a pair to
one, their average, as a mono amp hears them, and copies nothing, so the
input thread's readers use it too. The rig's meter alone reads a pair's
louder side (`HeardInput.peak()`), not the fold: one side near full
scale clips the interface however quiet the other is, and the fold
would halve it. The rig plays one input centered, as
a guitar amp is mono (`RigChain.Route`): `RigChain`'s first node, an
`AUConverter`, maps it to one channel, the units are mono up to the
room, and the room plays it centered (the converter won't map one
input to two sides, and Apple's reverb renders silence from one channel
to one). A pair through the rig is folded the same way, by a mixer after
the converter (the converter sums nothing); passed through, My Pedal's
Sound, the units carry its left and right as they come,
so `RigPlayer.passThrough(_:)` connects the rig anew for a pair, at once
while it plays. The meter and the looper's capture as it comes in read
the chosen input from the input bus; its capture after the rig reads
the rig's first side, or both folded, for a pair passed through.

What the app plays reaches the input through the Mac's own microphone
with the sound out of speakers. `SoundPath` reads it from Core Audio
(`SoundDevice`): the input built in, and the output neither headphones
in the Mac's jack (the built-in output's source `hdpn`) nor Bluetooth,
taken for AirPods. Then the tuner takes what it hears while its
reference rings as nothing (`ReferenceTone.soundsUntil`, its output's
latency counted; the Tuner module's `OwnReference` decides): the
reference, in tune by definition, would read as the guitar. Core Audio
describes a device by its connection, so the rule can't tell apart:

- a USB microphone, or a display's or webcam's, which hears speakers
  too, from an interface's input: the reference reads as the guitar
  there, as before the rule;
- headphones on a USB, display or dock output from speakers: the tuner
  waits out each reference it needn't;
- a Bluetooth speaker from AirPods: the reference reads as the guitar.

The rig asks for headphones whenever the input is built in
(`PlayModel.needsHeadphones`, through `RigPlayer.inputIsBuiltIn`),
headphones in or not: it doesn't read the output.

Each failure but the reference tone's is said where the person next
meets it, in words the app already has, with what to do.
Every player declares a `Failure` with the case its caller acts on
(`noOutput`, `noInput`) and maps every engine error to it, the
package's rule. `RigChain.connect` passes it to `RigPlayer`, which maps
it.

| Who | What can fail | Throws | Said by, as |
| --- | --- | --- | --- |
| `PracticePlayer` | connecting the song, starting | `Failure.noOutput`, from its initializer | `PlayerModel.LoadFailure.soundUnavailable`: the song can't reach the speakers, with Try Again and Open Sound Settings |
| `MetronomePlayer` | connecting the click, starting | `Failure.noOutput`, from its initializer | `MetronomeModel.problem`: the Metronome window says at its top the metronome can't reach the speakers, with Try Again in Start's place, which makes the player anew; the bar's click shows No Click Sound, which, as ⌘K does, tries again, starting the click if it can, else opening that window |
| `BackingPlayer` | connecting, starting, playing | `Failure.noOutput`, from `loop`, playing nothing | `PlayAlongModel.problem` (`PlayAlongState.couldNotStart`) and `ScaleListener.problem`: can't reach the speakers; a scale's sound gives back the click it took |
| `TakeRecorder` | connecting the input, starting again | `RecordingFailure.noInput`, from `PracticePlayer.startRecording` | `PlayerModel.recordingProblem`: no input is connected. A refused connection is taken out and the song plays on; an engine that won't start again leaves the song unheard |
| `LiveInput` | tapping the input, starting | `Failure.noInput`, from `start` | `TunerInput`, as `TunerListening.couldNotListen(.noInput)`: no input is connected |
| `RigPlayer` | any connection or tap, starting | `Failure.noInput`; stops, connected anew at its next start | `PlayModel`: if it was playing, the guitar's sound stopped (`.stoppedByItself(.inputStopped)`); at Turn Amp On, no input is connected (`.unavailable(.noInput)`); while stopped, nothing until then |
| `ReferenceTone` | connecting, starting, playing | nothing: its `catch` says why it carries on | not said (#580): the tone is unheard, as with no sound device. No state depends on it, but the tuner's reference, Learn's notes, the Quiz's ear questions and the chord step go silent |

An initializer that can't throw connects nothing: its first start
does (`BackingPlayer`, `ReferenceTone`), through
`connectToMainMixerIfUnconnected` (`EngineWiring.swift`), which leaves
a node already connected alone. A rig whose engine refused a
change is stopped and rewired whole as it next starts, the looper in
it too (`RigPlayer.rewire`), so it never says it plays while something
isn't heard. `RigChainTests` and `RigPlayerRefusalTests` provoke a
refusal offline (a node outside the engine, a bus already tapped); the
other paths need a device, or a format the engine refuses, and no
player is given one. A new player takes two seams. One is a
`package init(engine:)`, as `RigPlayer` has, so a unit test runs it on
an engine in manual rendering mode and makes it refuse: a node of its
taken out of the engine, found through `engine.attachedNodes`, or its
bus tapped first, as `RigPlayerRefusalTests` does. The other, if the
app makes the player, is a form that plays nothing (`silent:`,
`output: .offline`), which its model picks under UI test and in
previews (App/CLAUDE.md, *Previews*). `TakeRecorder(engine:)` is a seam
of another kind: a sink can't run offline, so a test hands its receiver
a block itself and reads back what it recorded. The app's sentence is
checked under UI test through a hook that makes the player fail:
`UITestLibrary.soundUnavailable` (`PRACTICEKIT_UI_TEST_SOUND`, in
`CantPlayUITests`: the song and Play Along; in `DrillStepUITests`: a
scale's sound, and the click it gives back),
`UITestLibrary.metronomeUnavailableAtFirst` and
`UITestLibrary.metronomeUnavailable` (the same variable, in
`MetronomeUITests` and `ClickUnheardUITests`: the click, its Try Again,
and ⌘K's and No Click Sound's) and
`UITestLibrary.inputFailsToStart` (in `RunInputUITests`: Record in a
run). A path only a device reaches is checked by ear, and named
unverified in the pull request until it is.

## Takes on disk

A take is the person's own: kept for whoever practiced as it was
recorded, never listed, played, changed or sent for anyone else.

- **`TakeFiles` is the only reader and writer of takes' sounds.** A
  song's takes' sounds are in `takes/<person ID>/` beside it, each
  `<take ID>.flac`; each take's row (`TakeRecord`: where in the song it
  starts, its speed and pitch, when it was recorded, whether it plays
  along) is the journal's, which lists them
  (`Journal.takes(of:recordedBy:)`), says whether others keep any
  (`othersHaveTakes(of:besides:)`) and counts a person's own
  (`takeCount(recordedBy:)`). Every read, change and delete names the
  person (`recordedBy:`); only Move to Trash looks at everyone's sounds,
  and lists none: `TakeFiles.count(in:practicing:among:)`, in one read,
  for what goes with the song's folder, split into the person
  practicing's, the other people's and how many they are, and the rest,
  nobody's in particular.
- **A take's sound comes before its row, and goes before it.** A save
  writes the sound, then the row (`TakeRows`, in the Journal module,
  which holds a row while the journal is closed, writes it once another
  opens, and refuses one for someone removed, deleting its sound); a
  delete (`TakeDeletion`, in the Journal module, the file moves passed
  in) moves the sound to the Trash first
  (`TakeFiles.trash(_:recordedBy:in:by:)`, by the app's Trash, a test's
  never the Mac's), one gone already counting as deleted while the
  song's folder is there (with the folder gone, as its drive is, the
  sound may come back with it, so `songFolderGone` or `libraryGone` is
  thrown, and the take stays listed), then removes the row, giving the sound back if the journal refuses, and Edit ›
  Undo adds the row back, then puts the sound back
  (`putBack(_:as:recordedBy:in:)`), taking the row out again if the
  Trash lost the sound meanwhile. On a drive with no Trash (the app
  looks first; `trash` throws `noTrash` there) the app asks, then
  deletes the sound for good (`TakeFiles.delete(_:recordedBy:in:)`),
  then the row. So no row outlives its sound but one
  whose sound went outside the app, which the list shows as missing,
  with Delete, as it shows a sound that can't be read
  (`TakeFiles.Unplayable`).
- **A take is saved off the main actor, through `TakeSaves`**, which
  counts it, by its recorder, until it is written, so Quit waits for
  every save (`stillSaving(after:)`) and a person's removal for theirs
  (`stillSaving(recordedBy:after:)`). Two saves can't wait, and are
  made at once on the main actor: a take being recorded as its song
  goes to the Trash, saved into its folder first
  (`PlayerModel.keepRecordingAtOnce`), and a take's Try Again. A save
  makes the song's `takes` folder and the person's, never the song's
  own: a song gone to the Trash isn't made again
  (`LibraryProblems.TakeFolderFailure.songFolderGone`, or `libraryGone`
  when the library's `Songs` folder went with it, as a drive
  disconnected takes it). A save or a delete that failed throws why,
  read from what the file system threw (`TakeFiles.failure(of:in:)`):
  the folder or the library gone, the song's drive full, named, or the
  folder that can't be changed, the song's `takes` folder or, before it
  has one, the song's own, which Show in Finder selects.
- **No take is saved for someone removed.** Not by the waiting, which
  has a limit: a take that failed is said as its recorder's
  (`PersonProblems.say`), which their removal drops and refuses from
  then on (`LibraryProblems.personRemoved`), so neither Try Again nor
  Quit saves it for them. A save of theirs that lands after the
  deletion is dated as it stopped, before the removal, and deleted as
  the library next opens.
- **A removed person's takes go with them** (`RemovedPeoplesTakes`):
  the journal keeps them on record from the write that begins their
  removal, with when (`Journal.removedPeople()`), for good; their rows
  go with the removal, first of all theirs, and their takes' sounds
  are deleted from every song once theirs being saved are, and again
  each time the library opens, so a take of theirs found later (a song
  dragged back from the Trash, a take saved after they went) goes too.
  Only what they recorded until their removal goes, each sound by its
  file's date, and their folder once it's empty: someone restored on
  another Mac under the same ID may record into a library shared with
  this one. A folder of theirs that can't be read, which may be for a
  moment, keeps all of theirs in that song; the song is named, and the
  next opening tries again. A take is dated as it stopped, not as its
  save ends. Once every take of theirs
  went, the journal forgets their name (`forgetName(ofRemoved:)`), and
  one found after that can't be deleted is said as a person removed's,
  unnamed.
- **Something new about a take** (a name, a mark) goes in its row,
  `TakeRecord`, through the journal, never in a file beside its sound.

## Tests

- **Render offline, on the test's thread.** `PracticeRenderer.render(_:into:)`
  takes a `PlaybackControl` block by block; a player built with
  `output: .offline` runs its real render block through
  `renderOffline(frames:)`. Both are deterministic to the sample.
  `RigLooper` runs its own render and capture blocks with the host times
  a device would give them (`renderOffline(frames:atHostTime:)`,
  `receiveOffline(_:atHostTime:)`), as its capture is placed by them
  (`RigLooperTests`). A rig plays on an engine in manual rendering mode
  (`RigPlayer(engine:)`, a `package` seam), which opens no device: it
  connects, starts and stops as on the Mac's devices (`RigPlayerTests`).
  The song's player and the metronome take an engine the same way
  (`PracticePlayer(stems:engine:)`, `MetronomePlayer(engine:)`), so a
  test stops it as a change of sound device does, and checks that what
  the last block published no longer counts in (`PracticePlayerTests`,
  `MetronomePlayerTests`). The tuner's input does too
  (`LiveInput(engine:channel:)`), and it and the rig hear a two-input
  interface fed offline (`TwoInputInterface`), the guitar in either
  input, or a stereo pedal in both: the tuner and the meter read it, and
  the rig plays one input centered and a pedal's sound in stereo
  (`LiveInputTests`, `RigPlayerTests`, `RigStereoPairTests`). So does the
  reference tone (`ReferenceTone(engine:)`). The tuner's pitch detector
  measures the notes the app plucks: each in tune to half a cent
  (`PluckedStringTests`), at the person's pitch of A (`PitchOfATests`).
  A take's receiver is handed a block on a thread of the test's own, as
  the input thread would, and what it recorded is read back
  (`TakeRecorder(engine:)`, `TakeInputThreadTests`); the receiver's
  isolation is lint's to hold, not the test's (*Which code runs where*).
- **The looper's UI tests drive a stand-in.** Under UI test there is no
  engine, so `LooperModel` renders a `LoopTrack` itself and takes up the
  rig's stops as `LooperShared`'s render block does; `RigLooper`'s own
  blocks, and the capture they place, are checked only in
  `RigLooperTests`.
- **A test can check** what is heard and where (samples, the playhead, a
  halt, the loop's passes), that a hand-off keeps what it handed (a `weak`
  reference, as `HandoffTests` does), and that a control copied each block
  is plain data (`_isPOD`).
- **A device change is posted by the test**
  (`DeviceChangeObserverTests`), as the engine would post it, and a
  source double changes device under the tuner's input
  (`TunerInputTests`); a real one needs an interface plugged in by hand,
  as does the default input changing, which only the Mac's own Sound
  settings change (`DefaultInputObserverTests` checks only that Core
  Audio takes the listener). What is read from a device is tested apart
  from the read: the sound path's rule on the transports and sources
  this Mac's devices report (`SoundPathTests`), and an input's count
  over its streams (`SoundDeviceTests`).
- **Two threads, where a test can.** The ring and the hand-off cross
  between a thread of the test's own and the main actor
  (`ThreadCrossingTests`), as the input and render threads cross them, and
  the song renders on a thread of the test's own, through the engine the
  test gave its player, while the main actor changes it
  (`RenderThreadTests`), as the reference tone does while the main actor
  plays and stops its sounds (`ToneRenderThreadTests`). Nightly CI runs
  this module's tests under Thread Sanitizer (`just test-tsan`,
  `.claude/rules/ci-cd.md`), which reports a read on one thread of what
  another writes unordered, and knows Synchronization's atomics and
  `Mutex`. It sees only code built with it: a test reads what crossed by
  subscript, in its own code, never through a standard library copy or
  iterator (`append(contentsOf:)`, `for sample in buffer`), whose code was
  built without it (2026-12-29: the ring's store made `.relaxed` showed
  nothing until the test read by subscript). A test that crosses threads
  goes in `TestPlans/ThreadSanitizer.xctestplan`, by its target.
- **A test can't check** the rules above, but for the tone's frees,
  which a debug build checks (*Free*). Nothing counts allocations or
  lock waits, so "never allocates" holds by construction and review, and
  the other players' blocks run on the test's thread, so no test sees a
  race of theirs. Nor can it see a device: offline `presentationLatency`
  is 0, a player's blocks carry no host time (no take anchor is
  published), and recording offline records silence from where the song
  plays once the take began: the position, or where a seek since moved it,
  as Play's own jump does. No test opens the speakers or an input
  (`.speakers`, `RigPlayer()`, `LiveInput(channel:)`); CI has none.

## Explicit state machines

Each mode is an `enum` (root `CLAUDE.md`, *State machines are declared*);
ARCHITECTURE.md's table has them all. Here, and in the playback section's
other modules:

| Machine | Type | Tested in |
| --- | --- | --- |
| Why playback stopped by itself | `PracticeRenderer.Halt` | `PracticeRendererTests`, `PracticePlayerHaltTests` |
| What the song's player is doing: paused or playing, and what is recorded along | `SongPlayback` | `SongPlaybackTests`, `SongPlaybackRunTests`, `SongPlaybackRefusalTests` |
| Position, loop and passes | `Transport` | `TransportTests` |
| Loop marking (`[` and `]`), and the part a loop was set for | `LoopMarker` | `LoopMarkerTests` |
| What is recorded along | `RecordingAlong` | `RecordingAlongTests` |
| The looper on the render thread | `LoopTrack.Phase` | `LoopTrackTests` |
| A reference tone's voice on the render thread: silent, ringing, or dying away under the next sound or a stop | `ToneVoices.Voice` | `ReferenceToneTests`, `ToneRenderThreadTests` |
| The looper in the rig, and the rig's stops it has seen; stopped out of it, its layers kept until Clear | `LooperEngagement` | `LooperEngagementTests` |
| The metronome clicking or counting in, a lead-in by the settings it began with | `ClickState` (Metronome) | `ClickStateTests` |
| Whose the metronome's click is: the person's or a step's, lent to a sound or not | `MetronomeOwner` (Metronome) | `MetronomeOwnerTests` |
| Which click the bar starts and stops, and the hand-off between the song's and the metronome | `ClickHandOff`, carried out by `ClickOwners` (Metronome) | `ClickHandOffTests`, `ClickHandOffSequenceTests`, `ClickOwnersTwoWindowsTests` |
| The song's own click, on or off at a kept level | `SongClickSetting` | `SongClickSettingTests` |
| The click played on over the paused song, on the render thread: silent, clicking, or the song waiting for it at Play | `ClickPlayedOn` | `ClickPlayedOnTests` |
| The click played on over the paused song, on the main actor, and where the beat lights count it from: not played on, playing on, handing over at Play, or stopped at Play | `PlayedOnCount` | `PlayedOnCountTests` |
| The song's own click on the main actor: its setting, held or not, and the click played on, through the hand-off's steps and the song's events | `SongClickState` | `SongClickStateTests` |
| What plays along on Play: stopped, playing or unable to start, set by its model | `PlayAlongState` | `PlayUITests`, `CantPlayUITests` |

The rest of the app's machines, the launch tuner's and Song Tempo's
among them, are in ARCHITECTURE.md's table.
