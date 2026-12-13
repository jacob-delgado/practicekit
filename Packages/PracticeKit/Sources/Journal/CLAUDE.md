# Journal (`Sources/Journal/`)

The person's practice as kept: SwiftData models in versioned schemas,
and the reads a screen works from. The package's `CLAUDE.md` still
applies; this names the state worked out here, so a change to it
starts from its type and its tests. ARCHITECTURE.md, *State machines*,
maps the rest.

## State machines

- **Progress's tempo chart** (`Sessions/TempoChart.swift`): the lines
  with a day in the range and the one charted, with all it shows,
  worked out from one `TempoChart.Read`. The line charted is the one
  wanted if it has a day in the range, else the most recent; choosing
  another charts it from the same read (`charting(_:)`), so the line
  named and its data never come from two reads. The app's
  `ProgressModel.tempo` holds it. Tests: `TempoChartTests`.
- **Who's practicing** (`People/PersonSwitch.swift`,
  `People/PersonSwitcher.swift`): a switch to someone else is one step,
  as logging out and in would be. `PersonSwitch` holds the order
  (stopping, saving, closing, building) and refuses a choice while a
  session is open, during a switch, or of whoever practices;
  `PersonSwitcher`, the one writer of who's practicing, runs each stage
  over every part that joined (each window, the metronome, the pedals)
  before any part does the next. A stage never posts a notification or
  runs a modal: the switch is synchronous, so nothing can start or
  choose mid-switch. The app's `PeopleModel` holds it. Tests:
  `PersonSwitchTests`, `PersonSwitcherTests`.
