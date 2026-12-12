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
  `ProgressModel.tempo` holds it. Tests:
  `Sessions/Tempo/TempoChartTests`.
