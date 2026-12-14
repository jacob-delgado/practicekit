# Journal (`Sources/Journal/`)

The person's practice as kept: SwiftData models in versioned schemas,
and the reads a screen works from. The package's `CLAUDE.md` still
applies; this names the state worked out here, so a change to it
starts from its type and its tests. ARCHITECTURE.md, *State machines*,
maps the rest.

## State machines

- **A song past full speed** (`Sessions/ColdRuns.swift`):
  `FullSpeedStage`, `belowFullSpeed`, `atFullSpeed(since:,
  coldRunDays:)` or `ready`, built afresh from each day's held tempo and
  its cold runs (`ColdRunPoint`). `ColdRunDays` counts the clean cold
  runs since the last missed one, after the day full speed was first
  held, of those that try the song alone; `PlayingAlone` is that one
  rule (full speed, the guitar off, the band's key), which Coaching's
  `HowPlayed` asks too, so the coach and Progress never disagree.
  Coaching's `ColdRunDay` and `ColdRunMilestone` read them. Tests:
  `FullSpeedStageTests`, `PlayingAloneTests`.
- **Progress's tempo chart** (`Sessions/TempoChart.swift`): the lines
  with a day in the range and the one charted, with all it shows,
  worked out from one `TempoChart.Read`. The line charted is the one
  wanted if it has a day in the range, else the most recent; choosing
  another charts it from the same read (`charting(_:)`), so the line
  named and its data never come from two reads. The app's
  `ProgressModel.tempo` holds it. Tests: `TempoChartTests`.
- **Who's practicing** (`People/PersonSwitch.swift`,
  `People/PersonSwitcher.swift`): a switch to someone else is one step,
  as logging out and in would be. `PersonSwitch` holds who practices and
  where a switch is: only a choice can be refused (while a session
  holds who's practicing, during a switch, or of whoever practices),
  and the switcher reads how a session holds it from its parts
  (`SessionHold`: running, or its summary showing); once begun, it moves
  through stopping, saving, closing and building with `advance()`.
  `PersonSwitcher`, the one writer of who's practicing, runs that loop:
  each part that joined (each window, the metronome, the pedals, the
  tuner, a Review window's takes) takes each stage before any part
  takes the next. A part decides every stage
  (`take(_:toward:)` has no default), takes it synchronously, never
  posting a notification or running a modal, and is held weakly. The
  app's `PeopleModel` holds the switcher; the app's `CLAUDE.md`, *Who's
  practicing*, says how a model takes part. It lives here, beside the
  SwiftData models, because what it switches between is the journal's
  `Person`. Tests: `PersonSwitchTests`, `PersonSwitcherTests`.
