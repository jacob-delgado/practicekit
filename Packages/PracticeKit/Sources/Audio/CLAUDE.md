# Audio (`Sources/Audio/`)

Sound files and what plays them: reading and writing audio, a file's
playback, and sounds played in turn. The package's `CLAUDE.md` still
applies; this names the state that lives here.

## State machines

- **Sound file playing** (`SoundPlayback`): `stopped` or
  `playing(sound)`; a sound's end stops it unless another started
  since. Tests: `SoundPlaybackTests`.
- **Sounds in turn** (`SoundSequence`): no enum, as the task playing
  is the whole state. A new sequence, or `stop()`, ends the one
  playing, so sounds never overlap; its waits go through a seam a test
  replaces. The Daily Quiz, the Theory page and the chord step each
  hold one. Tests: `SoundSequenceTests`.
