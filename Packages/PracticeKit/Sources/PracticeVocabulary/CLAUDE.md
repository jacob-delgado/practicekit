# PracticeVocabulary (`Sources/PracticeVocabulary/`)

The words the journal stores and every module shares: the step of the
method a session's step played (`MethodStep`), the kind it is shown as
(`StepKind`) and what its time is known to be as the journal words it
(`KeptStepTime`), what a step or a goal works on (`PracticeItem`),
why the coach offered help, what it suggested and how far a slow-down
slows (`HelpReason`, `CoachSuggestion`, `SlowDown`), how a quiz question
went (`QuizOutcome`), what it asks about and how hard (`QuizTopic`,
`QuizRank`) and a topic's standing with its rating step
(`QuizStanding`), the day a session, a play or a goal counts for
(`DayNumber`, a count of days, one definition of a day for every
module), the four stems (`Stem`), a stem's fader strip (`StemSettings`, `Placement`), a
song's own click (`SongClickSetting`), and in `Song/` a song's facts as
the journal keeps them (`SongFacts`, `FoundSong`, `SongTempo`, `SongKey`,
`SongTuning`, its sections `SongSections`, each named by its
`SectionID`, its chords `SongChords` and
`ChordTimeline`, its lyrics `SongLyrics`, its tab `AdoptedTab`, its
bar `SongBar`, and its folder found in the Trash, with when it went
there, `SongFolderInTrash`), with a run's and a goal's tempo (`RepTempo`,
`TempoTarget`, and `TempoGoalUnit`, what a goal's tempo is typed in),
in `Setup/` how a person set a song up in the player, theirs alone
(`SongSettings`, `SectionRigs`, `RigSlot`), in `Takes/` a take as the
journal keeps it, with the pitch the song played at as it was recorded
(`TakeFacts`, `PlayedPitch`), in `Gear/` a person's gear: a rig
(`Rig`) and a change to one, setting by setting (`RigEdit`), what each pedal does (`ControllerMap`, its `MIDITrigger`s
and `KeyTrigger`s, and each `ControlAction`) and the input the guitar
is plugged into (`InputChannel`), and in `Words/` the
English the modules' sentences share (`Int.spelledOut`). It depends
only on Theory, the music's own values, so the journal can name them
without importing Practice, Quiz, Library or AudioEngine. The package's
`CLAUDE.md` still applies; this adds what holds here.

- **A raw value is a stored format.** The journal keeps these values by
  their raw values, and reports carry some of them, so a case is never
  renamed and a raw value never changes. Add a case; never rename one.
- **A day number's raw value is the journal's.** `DayNumber(kept:)` and
  the ranges of raw values a read seeks by are `package`: only the
  journal keeps a day as a number and reads by one; every other module
  takes a `DayNumber` from a date and compares, subtracts or converts it
  back with `start(in:)`.
- **A quiz topic's standing is here, not in Quiz,** because the journal
  folds each quiz day's answers onto the day before's standings with
  `QuizStanding.answering(_:right:)`, and the journal can't import Quiz
  (as the clean-in-a-row count, `PracticeMethod.cleanInARow`, came
  here for the journal's folds). The bands'
  starts a chart marks are `package`; the words said about a standing
  (`keptRankSaid`, `RatingChange`) stay in Quiz with its screens.
- **Values only.** No file I/O, no SwiftData, no audio: a type that needs
  any of them stays in its module, with an extension there if it must
  reach one of these (`PracticeStep.item(pathScale:review:)` in
  Practice, `MixSettings` in AudioEngine).
- **`StemSettings` stays plain data.** The audio thread copies it from
  block to block inside `MixSettings`, so it holds nothing on the heap: no
  `String`, array or class. `PracticeRendererTests`'
  `aControlHoldsNothingOnTheHeap` (`_isPOD`) guards it through
  `PlaybackControl`.
