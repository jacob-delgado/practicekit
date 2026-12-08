# Audio engine (`Sources/AudioEngine/`)

Everything the app sounds or hears, through `AVAudioEngine`: the song's
stems, the metronome, the rig and its looper, backing loops, reference
tones, the tuner's input and recorded takes. Code here runs on threads that
must never stall, so the rules are about what each thread may do. They are
written from what the code does.

## The threads

- **Main actor.** Every player type is `@MainActor`. It builds and rewires
  the engine, writes the controls, and reads what the audio threads publish.
- **Render thread.** An `AVAudioSourceNode` render block: the song
  (`RenderShared` running `PracticeRenderer`), the metronome
  (`MetronomeShared` running `ClickTrack`) and the looper (`LooperShared`
  running `LoopTrack`).
- **Input thread.** An `AVAudioSinkNode` receiver block: a take's capture
  (`TakeRecorder`'s `Capture`) and the looper's dry capture. It is real-time
  too; everything below holds for it.
- **Tap thread.** An `installAudioTap` closure: the rig's meter, the
  looper's wet capture and `LiveInput`. It is not the render thread, so it
  may allocate (`LiveInput` copies each block into an array), but it hands
  results on only through atomics, a `SampleRing` or a `@Sendable` callback,
  never main-actor state. Make the closure outside the main actor
  (`LiveInput.tap` is `nonisolated static`).

## On the render and input threads

- **Never allocate.** Everything a callback touches is allocated before it
  runs: the renderer's scratch and jump buffers, the heard timeline, the
  pending clicks and take changes, the sample rings, the looper's layers.
  Arrays are written in place by index, never appended to or built. A fixed
  array that fills drops what doesn't fit (a ring drops and counts it)
  rather than grow.
- **Never wait for a lock.** State from the main actor is a value in a
  `Mutex` the main actor writes with `withLock`; a callback takes it with
  `withLockIfAvailable` and, when the lock is busy, plays on with the copy it
  kept last block (`lastControl`). Results go back through `Atomic`s, or a
  `withLockIfAvailable` write that is tried again next block when it misses
  (the playhead: a seek counts as taken up only once a playhead after it is
  out).
- **Never free.** A callback may drop a reference only while the main actor
  still holds one, so ARC never frees memory there. The beat list and the
  spoken count's words are handed over once and kept for the player's life;
  a take list is kept until the render thread publishes (`takenGeneration`)
  that it has moved past it; `Handoff` keeps the value it replaced one
  hand-off longer; `RigLooper` keeps every groove bar it handed over.
  `PracticePlayer`'s `isolated deinit` stops the engine before the take
  lists it keeps for the render thread go.
- **No file I/O and no Objective-C, with one exception today:**
  `AVAudioTime.seconds(forHostTime:)`, which turns a block's host time into
  seconds for the song's playhead and take anchor and the looper's capture.
  Add no other.
- **Shared state lives in one class.** What the main actor and a callback
  share lives in one `final class` marked `@unchecked Sendable`
  (`RenderShared`, `MetronomeShared`, `LooperShared`, a take's `Capture`),
  whose doc comment lists what is synchronized and what only the audio
  thread touches. That list is the proof the `@unchecked` asks for; keep it
  true.

## Timing

- **What plays with the song renders in the song's callback.** The song's
  click (`SongClick`) and the takes (`TakeVoice`) are placed at the output
  frame their source frame becomes, through the stretcher's delay, and mixed
  after the stretcher, so the click is never transposed. They count output
  frames, not clock time, so they cannot drift. Never move either to a node
  or timer of its own.
- **The metronome is sample-accurate.** `ClickTrack` places each click on a
  frame of its own callback, and a settings change takes effect from the
  next click. The metronome and the rig ask the device for a 128-frame I/O
  buffer (`MetronomePlayer.lowLatencyFrames`) so a sound is heard sooner; a
  device that refuses only makes it later, never off time.
- **One engine, one clock.** The looper plays in the rig's engine, so the
  guitar, the backing and the loop share a clock; a backing loop is scheduled
  once with `.loops`, so the player node repeats it sample for sample.
- **Host time crosses threads.** The playhead (`PlayheadStamp`) and a take's
  place (`TakeAnchor`) are stamped with the block's host time; the main
  actor works out what is heard from there, with the device's latency
  (`PracticePlayer` reads it again each time playback starts).

## Wiring the engine

- The graph changes on the main actor, and a node's connections change with
  the engine stopped (`RigPlayer.rewire`, `TakeRecorder.start`).
- Use macOS 27's calls: `connectNode`, `installAudioTap`, `playAudio()`,
  `withAudioUnit` and `withAUAudioUnit` (which run their closure before
  they return, on the caller's thread). The first three throw: surface the
  error, or, where carrying on is right, say why in an explicit `catch`.
- macOS 27's real-time-safe blocks (`AVAudioSourceNode`'s and
  `AVAudioSinkNode`'s `realtimeSafe` initializers) are unavailable in Swift:
  "Swift is not supported for use with audio realtime threads." The
  callbacks here use the ordinary blocks, and the rules above are what keep
  them safe.

## Tests

- A player that can run without a device takes `Output.offline`: manual
  rendering, and `renderOffline(frames:)` returns the samples to assert on.
  The renderer, `ClickTrack`, `LoopTrack` and `SampleRing` are tested
  directly, with no engine.
- What needs a live device (input, the output's buffer size) can't run in
  the unit tests: say so in the commit, and name the UI suites that reach it.
