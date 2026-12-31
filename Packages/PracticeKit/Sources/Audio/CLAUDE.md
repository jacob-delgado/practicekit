# Audio (`Sources/Audio/`)

Sound files and what plays them: reading and writing audio, a file's
playback, and sounds played in turn. The package's `CLAUDE.md` still
applies; this names the state that lives here.

## State machines

- **Sound file playing** (`SoundPlayback`): `stopped` or
  `playing(sound)`; a sound's end stops it unless another started
  since. Tests: `SoundPlaybackTests`. `SoundFilePlayer` plays the file
  and says its end on the main actor, never once stopped or another
  started. Tests: `SoundFilePlayerTests`, whose sound played to its end
  runs only on a Mac with a sound output, which a CI runner may lack.
- **Sounds in turn** (`SoundSequence`): no enum, as the latest
  sequence's task, playing or ended, is the whole state. A new
  sequence, or `stop()`, ends the one
  playing, so sounds never overlap. Each step is due when its place
  says, counted from the first, not from when the last one played, so
  a sound that takes time to make (a pluck) holds no later one back.
  One found due already, after a stall, plays at once and the rest
  count from it, never two in one turn, as the tone sounds only the
  latest it is handed between blocks. Its clock and its waits go
  through seams a test replaces. The Daily
  Quiz, the Theory page and the chord step each hold one. Tests:
  `SoundSequenceTests`.
