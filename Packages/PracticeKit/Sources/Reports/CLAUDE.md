# Reports (`Sources/Reports/`)

A report and its reply are files opened on other people's Macs, in
whatever version of PracticeKit they run, so their formats change only
by these rules (docs/design.md, *Report file*, says what a person sees).

- **A field added within a version is optional**: a file made before
  it was added lacks it, and reads it as absent.
- **`PracticeReport.currentVersion` goes up when a field changes
  meaning or becomes required.** `read(from:)` refuses a newer file, and
  one older than `FileHeader.oldest`, before decoding the rest, and reads
  any other as this version's: raising the version, decide in `oldest`
  whether an older file is still read or refused.
- **Every field version 3 holds is required** unless nil says something
  of its own (a step with no tempo, a session never rated):
  `ReportFileTests`' `Required` lists them, and a file missing one is
  refused as damaged.
- **`ReplyDraft`, the reviewer's kept copy, is the other way round**: a
  field missing reads as empty, and its `currentVersion` goes up only
  when a field changes meaning, so a reply kept by another version still
  reads.
