# Architecture

## Shape

```text
App/ (SwiftUI, thin)  ──links──▶  Packages/PracticeKit (Swift package, all logic)
   │                               └─ one module per responsibility, each tested from the CLI
   └─ embeds ──▶  Packages/LAME (LAME, LGPL, as its own dynamic library, which Pipeline links)
```

The app target holds scenes, views and view models only. Everything that can
be tested without a window lives in the `PracticeKit` package, whose modules
are added as features land:

| Module | Responsibility | Status |
| --- | --- | --- |
| `PracticeVocabulary` | the words the journal stores and every module shares: a step's kind, what a step or goal works on, a quiz question's outcome, a quiz topic, rank and standing with its rating step, the day a row counts for, the stems and their fader strips, a song's own click, a song's facts with its tempo and key, and a person's gear: a rig, what each pedal does and the guitar's input; it depends only on Theory | started |
| `Audio` | shared audio values (`AudioSamples`, `Semitones`, `Decibels`), a sound file playing, and sounds played in turn | started |
| `Library` | where the song library lives and what is in it, and what failed in it and whose it is (`Problems/`: `LibraryProblems`, `PersonProblems`) | started |
| `Analysis` | tempo, tuning, loudness, true peak, waveform peaks (Accelerate) | started |
| `Separation` | Demucs `htdemucs_ft` on Core AI, model download and verification, writing stems | started |
| `Stretch` | time-stretch and pitch-shift (Signalsmith Stretch, MIT) | started |
| `AudioEngine` | live playback of four sample-locked stems, loops, the song's click, takes, the rig, the looper, what plays along (drone, grooves, chord loops), the metronome's player, and the live input the tuner hears (`LiveInput`) | started |
| `Pipeline` | import (separate) and export (render practice mixes) | started |
| `Journal` | the practice journal in SwiftData: people, their settings (preferences with the sound devices they chose, rigs, pedals, a second sitting waiting), and what they practiced, with copies of what a screen would otherwise read a whole history for (each song's and section's days, a song's reviews, each quiz day's standings), kept current by the writes that change their sources and rebuilt when the rules that make them change (docs/data-model.md, *Derived data*); and who's practicing, switched as one step (`PersonSwitch`, `PersonSwitcher`), with the preferences of whoever practices held for the whole app (`PreferencesModel`) | started |
| `Navigation` | Back and Forward through the screens of a window | started |
| `Metronome` | metronome settings, synthesized click sounds, sample-accurate click track, tap tempo, and which click plays: the hand-off between the song's own and the metronome (`ClickHandOff`, `SongsBeside`, `OwnClickHeard`); AudioEngine's `MetronomePlayer` plays it | started |
| `Tuner` | pitch detection (YIN) and what the tuner shows: note, cents, string, advice; it hears through AudioEngine's `LiveInput` | started |
| `Practice` | the method: its rules, session plans, the rep coach, the session clock, and how flash cards are dealt and boxed | started |
| `Theory` | notes, scales and where they fall on the neck (positions open and 1–5), and the flash cards and Theory page they make | started |
| `Quiz` | the Daily Quiz: questions generated from music theory and the chord database, the planner, ratings and scoring, and a day's run and results | started |
| `Tabs` | tabs read from Guitar Pro 7 and 8 and MusicXML, lined up with the song | started |
| `Controllers` | MIDI pedals and controllers: listening with CoreMIDI for their presses, which PracticeVocabulary's `ControllerMap` turns into actions | started |
| `Reports` | practice reports and replies as `.practicekit` packages, and taking a reply in | started |
| `Coaching` | the coach's lines and verdicts that read the journal's record: how a run was played, as the journal keeps it and as the coach words it (`HowPlayed`); a song's practice before the session (`SongPracticed`) and the tempo its cold run asks for; how the first run is said (`FirstRunSaid`); which day a cold run can be, and why it counts (`ColdRunDay`); what a clean one did toward playing the song alone (`ColdRunMilestone`), and a missed one (`ColdRunMissed`); where a step's pass held (`StepPass`); next time's tempo (`TempoForNextTime`); a song's momentum from its recent sessions (`SongMomentum(recent:…)`); what Progress shows of a range's sessions (`RangeFigures`) and the spans getting better compares (`GettingBetterSpans`); and the practice a goal is measured by (`Journal.practice(of:from:asOf:calendar:)`). It exists because Practice doesn't import Journal (SwiftData): a coach rule that reads the journal's types goes here, one over Practice's own types (`ColdRunPrompt`, `RepCoach`) stays in Practice | started |
| `SongTempo` | a song's tempo confirmed or corrected in one write, its runs and goals read anew as shares of full speed, and undone | started |
| `Updates` | in-app updates with Sparkle, off in any build without the maintainer's EdDSA public key | started |
| `Acknowledgments` | the third-party components the app ships or downloads, read from the NOTICE in the app's `Contents/Resources/Licenses` with each license text it names there, for Help › Acknowledgments | started |

## The library on disk

The library (by default `~/Music/PracticeKit`, a Debug build's
`~/Music/PracticeKit Debug`) is the app's: each song is a folder in
`Songs/` named for its `SongID`, exactly its `uuidString`, and nothing
else in the library is listed. A song's facts (its title, tags, length,
tuning, and which tracks play) are in the journal's `SongRecord`, so a
rename changes no folder, and the scan lists a folder only once the
journal knows its song. The gain each track was stored at is in its own
FLAC tags, so it goes with the tracks wherever they go:

```text
Songs/<SongID>/
  stems-<uuid>/      drums, bass, other, vocals (.flac, 24-bit, each tagged with
                     the gain it was stored at); the folder the journal names
                     (`stemsID`) plays
  mixes/             exported practice tracks, <title> - <label>[ - N BPM].<ext> (`MixFileName`)
  Earlier mixes[ N]/ mixes from tracks since made again, on a disk with no Trash
  takes/<person>/    each person's takes' sounds, in a folder named for their ID:
                     <take>.flac each (`TakeFiles`); each take's row is the journal's
.practicekit/
  replies/              each report's replies (`ReplyDrafts`): <report>.json as last sent,
                        <report>.written.json as written since, and copies set aside,
                        <report>[.written].<date and time>.json and <report>[.written].damaged.json
.importing/<Mac>/<launch>/
  launch.lock           locked by the run of the app that made it, while it runs (`ImportLaunch`)
  <import>/             one import's work: song (its song's ID), <SongID>/stems-<uuid>/
                        (a new song whole, or a song's new tracks)
```

Import writes what isn't a song's own (`Sources/Pipeline/CLAUDE.md`,
*Assemble out of sight*). `.importing` is hidden, so the scanner and
Settings › Library never see it, and a window opening the
library sweeps what imports left there (`ImportSweep`). `Earlier mixes`
(`SongFolder.earlierMixes(in:)`) stays in its song's folder, where the
scanner never looks: Export never reads it, Settings › Library counts
only `stems-*` and `mixes`; Remove Song measures it and moves it to the
Trash with the song.

## The app's own folder

The journal is the app's, not the library's: it is kept in
`~/Library/Application Support/<bundle identifier>/`, so Release and Debug
keep theirs apart, and a UI test's launch in its library's temporary
folder (`.application-support/`).

```text
journal.lock        held while the app runs, so a second copy is told apart (`JournalLock`)
Journal/
  journal.store     the journal (SwiftData; docs/data-model.md, *Files beside the store*)
  journal.store-wal SQLite's log, and -shm its index
  journal.version   the journal's version, and fingerprints of its shape and its last build's values
Journal (set aside <when>)/                   a journal Start Over set aside, never deleted
Journal (earlier version, set aside <when>)/  one of an earlier shape, set aside as this build opened
```

Each person's settings are kept in the journal with them, so they
follow whoever practices and go with them when they're removed: their
preferences, with the sound devices they chose, their rigs, their
pedals, and a long day's second sitting waiting
(docs/data-model.md, `Person` and `PersonPreferences`). The app's own
settings (`AppSettings`, the Mac's `UserDefaults`) keep only what
belongs to the Mac: the library's folder, who practiced last, whether
an import keeps the Mac awake or notifies, whether to ask about online
lookups, the Settings pane open, whether the Trash shows, and which
notices of a journal started afresh were shown. A lint
rule (`app_storage_key`) keeps `@AppStorage` to those keys.

## State machines

Every mode is an `enum`, never inferred from Booleans and optionals
(CLAUDE.md, *State machines are declared*), so a contradictory state cannot
be written down and every `switch` is checked by the compiler. Where the
rules matter they live in the package as value types with tests. A few
rows hold no enum: a value worked out from one read, or a task, where
that value is the whole state.

| Machine | States | Where | Tested in |
| --- | --- | --- | --- |
| Playback halt | playing, `endOfSong`, `passesDone`; a seek clears the halt, and after the loop's passes counts them again, so Play plays on; a new loop or number of times lets the loop play on, its heard passes counted again with the transport's; the audio thread publishes it as one atomic value, which `PracticePlayer.halt` reads as `nil` while a seek waits | `PracticeRenderer.Halt`, `Transport.seek`, `PracticePlayer.halt` (AudioEngine) | `PracticeRendererTests`, `TransportTests`, `PracticePlayerHaltTests` |
| Song playback | `paused(RunTake)`, `playing(RecordingAlong)`; each transition is taken before the player is touched and says what to do: Play after a halt says where to start, Play or Record with the run armed says to start the run, an input that can't start is undone by a transition, a take ends as the song pauses, the loop moves past its pass or changes, or the song is moved, a pause in the run's count-in arms it again unmade (`PracticePlayer.isCountingIn`), and a move or a change of the loop there counts it in again, once, from the new place or where it stands, or to the new loop's start where it goes there (] or a part's Loop) or where the count-in was aimed at the old loop's start (`PracticePlayer.frameCountedInTo`), its take recorded again from the first click; a transition its mode doesn't take throws a refusal and changes nothing | `SongPlayback` (AudioEngine), `PlayerModel.playback` (app) | `SongPlaybackTests`, `SongPlaybackRunTests`, `SongPlaybackRefusalTests` |
| Loop marking ([ and ]), and the part a loop was set for | `none`, `startMarked`, `looping`, `loopingPart` | `LoopMarker` (AudioEngine) | `LoopMarkerTests` |
| The app's journal | `open(OpenJournal)`, `unavailable(JournalProblem: openElsewhere \| notOpened(Journal.OpenFailure) \| saveFailed(Journal.Unavailability?))`, `noLocation`; launch opens it, a failed save closes it, sorted by what stands in the way of its folder, Try Again opens it from unavailable only, and once Try Again failed (`triedAgain`), Start Over is offered (`newJournalOffer`) but on a full disk; a new library folder opens it afresh; each open goes up a generation every window is keyed by | `JournalState`, `JournalLock`, `Journal(storage:)` (Journal), `JournalHost` (app) | `JournalStateTests`, `JournalLockTests`, `JournalOpeningTests`, `JournalUnavailableUITests` |
| Session run | `underway(running(since:) \| paused(since:, byPerson \| macSlept))`, `askingToStop(underway, askedAt:)`, `ended(finished \| stopped \| interrupted, at:)`; every change takes its moment and throws when the state can't allow it, as a run marked while what it is played to counts in (`SessionRun.CountIn`, which every caller of `record` passes: the app's `SessionModel.stepCountIn`, from the step's player, `StepPlayer`, and its click, `StepClick`, in the count-in the step's own click start or a lead-in began, `ClickStarter`) | `SessionRun.State` (Practice), `ClickStarter` (Metronome) | `SessionRunTests`, `MarkedInACountInTests`, `ClickStarterTests` |
| Planned length | `unchosen`, `preset`, `other` | `PlannedLength` (Practice) | `PlannedLengthTests` |
| What to work on | a song (`whole` \| `part`) or none, and at most one drill of each kind; the song's chord changes go with the song | `PracticeFocus` (Practice) | `SessionPlanTests` |
| Session plan | suggested from the focus, edited (`setMinutes`, `add`, `remove`, `move`, `reset`), then approved; only an `ApprovedPlan` starts a session | `PlanDraft` → `ApprovedPlan` (Practice) | `SessionPlanTests`, `PlanOfferTests` |
| Day plan | the planned length (`PlannedLength`) and the sitting it is for (`first`, `whole`, `second(ofDay:)`); events (a length chosen, a day planned as one or two sittings, a session started, a false start, a second sitting restored) never refuse, and say whether to keep the person's second sitting for their return or forget it (`DayPlan.Kept`) | `DayPlan` (Practice), `TodayModel.day` (app) | `DayPlanTests`, `LongPlanUITests` |
| Today's plan | `waiting(chooseFirst \| tooShort(minimum:))`, `shown(draft, for: inputs, fit:)`, the draft as edited in Edit Plan; driven by events that take the plan as it stands, never rebuilt from what's chosen alone: the same choices keep it and its edits, the hour after tuning or a review's length read late refits only one as suggested and not while Edit Plan is open | `TodayPlan` (Practice), `TodayModel.plan` (app) | `TodayPlanTests`, `DrillStepUITests`, `PlanUITests` |
| Song momentum | `unread`, `moving`, `stuck(StuckTempo?)`; built from the song's tempo verdict, else its passes by day, with the stuck section's name | `SongMomentum` (Practice), `TodayModel.momentum` (app) | `SongMomentumTests`, `TodayUITests` |
| Today's sheet | none, `editPlan`, `pickSong`, `chooseScale`, `chooseChords`: one at a time, so the Session menu's Edit Plan…, Plan as…, Choose Scale…, Choose Changes… and Mark Today as a Lesson Day wait while one shows; every write goes through `TodayModel.open(_:)`, which refuses a second, and `close(_:)` | `TodaySheet`, `TodayModel.sheet` (app) | `EditPlanUITests` |
| Song past full speed | `belowFullSpeed`, `atFullSpeed(since:, coldRunDays:)`, `ready`; built from each day's held tempo and its cold runs: a cold run counts after the day full speed was first held when it tries the song alone (`PlayingAlone`: full speed, the guitar off, the band's key), and a miss starts the days again | `FullSpeedStage`, `ColdRunDays`, `ColdRunPoint`, `PlayingAlone` (Journal); `ColdRunDay`, `ColdRunMilestone`, `ColdRunMissed` (Coaching) | `FullSpeedStageTests`, `PlayingAloneTests`, `ColdRunDayTests`, `ColdRunTests`, `ColdRunMissedTests` |
| Rep coach | `awaitingColdRun`, `awaitingFirstRun` (a later sitting's warm first run, asked for alone), `counting(streak:, missesInARow:)`, `awaitingRunThrough` (a review's run, rated on its own), `awaitingOnceMore` (a review's slip held: the run once more), `done` (a step for the cold run alone, or a review taken); passed once the best streak reaches the method's number | `RepCoach.Phase` (Practice) | `RepCoachTests`, `SessionRunTests`, `CoachCountUITests` |
| Rig play timing | `off`, `offInSession`, `freePlay(since:)`, `inSession` | `PlayTiming` (Practice) | `PlayTimingTests` |
| Changes minute | `none`, or `chosen(change, ready \| running(until:) \| held(remaining:) \| counting \| saved(count))`; held while the session isn't running | `MinuteDrill` (Practice) | `MinuteDrillTests`, `ChordPairUITests` |
| Scale step | `learning(step, passed:)`, `passed(step, next:)`, `review(step, minute:, coldRun:)`, `pathDone`, `failed(sentence)`; the path's scale or the one chosen, after a passed scale due from memory | `ScaleModel.Mode` (app) | `ScaleStepUITests`, `ScaleReviewUITests`, `DrillChoiceUITests` |
| Review step's run through | `awaitingRun`, `askingIfItKeptGoing`, `askingWhereItSlipped(miss, among:)`, `rated(ending, slippedIn:)`; a later run is a rep (`alreadyRated`), and an answer it isn't asking is refused | `RunThrough.Phase` (Practice) | `RunThroughTests`, `ReviewUITests` |
| Scale review minute | `ready`, `countingIn(until:, minute:)`, `running(until:)`, `held(remaining:)`, `over`; held while the session isn't running | `ReviewMinute` (Practice) | `ReviewMinuteTests`, `ScaleReviewUITests` |
| Coach help | `hidden`, `offered(reason, suggestions, taken:)`; leaves with its step | `CoachHelp` (Practice) | `SessionRunTests` |
| Coach panel | `scaleFromMemory`, `freePlay`, `runThrough(run \| ifItKeptGoing \| whereItSlipped(among:))`, `firstRun(cold \| warm)`, `counting`, `loopingTheSlip(slippedIn:, after: runThrough \| onceMoreMissed)`, `awaitingOnceMore(slippedIn:)`, `done(coldRunAlone \| reviewed(cleanThrough \| cleanOnceMore))`; derived afresh from the session run, its step's run through and rep coach, and what the scale awaits (`CoachStage.ScaleAwaits`: its run from memory, free play after it, or runs in a row), and says what Return and Delete do there (`MarkKeys`), whether help is offered, what counts as clean above the marks and what VoiceOver hears as a run is marked | `CoachStage` (Practice), `SessionModel.coachStage`, `ScaleModel.coachAwaits`, `CoachView`, `CoachMarkRow` (app) | `CoachStageTests`, `MarkSaidTests`, `CoachUITests`, `ReviewUITests`, `ScaleReviewUITests` |
| Question gate | `noQuestion`, `opening(askedAt:)`, `open`; a run through's question takes answers only once it has shown for `QuestionGate.delay`, so a Return pressed for the run doesn't answer it | `QuestionGate` (Practice), `SessionModel.questionGate` (app) | `QuestionGateTests`, `ReviewUITests` |
| Song status | want to learn, working on, able to play, mastered | `SongProgress.Status` (Journal) | `SongProgressTests` |
| Import queue item | `waiting`, `importing(progress)`, `stopping(progress)`, `imported(as:, found:)`, `partlyImported(as:, without:, found:)`, `alreadyInLibrary(as:)`, `stopped`, `failed(failure)`; the person's commands (Stop, Don't Import, Import Again) throw a `Refusal` where they don't apply, and the work's reports concern only the song importing; a song Stop was pressed for settles stopped, whatever it throws before its tracks are in; `Item.again` names the row's command, Separate Again for a song the library has | `ImportQueue.Status` (Pipeline) | `ImportQueueTests`, `ImportQueueCommandTests`, `ImportFailureTests`, `ImportUITests` |
| A window's import run | `idle`, `running(task)`, `closed`; songs wait for the model, asking once to download it, and import one at a time while it is ready; the window's closing ends the run, stopping the song importing; Don't Import on a song just begun stops it, and Import Again on a song the library has come to have asks first | `ImportRunner.Run` (Pipeline), `ImportModel` (app) | `ImportRunnerTests`, `ImportRunnerModelTests`, `ImportUITests` |
| Separation model | `checking`, `missing`, `downloading(fraction)`, `paused(fraction)`, `ready(folder)`, `verifying(folder)`, `wontStart(folder)`, `downloadFailed`, `noFolder`; one for the app, kept by `PracticeKitApp` and handed to each window, looked for on disk once, as it starts; a failed load verifies the files, once a launch (looked for each time), deleting a damaged model, to be downloaded again, and keeping a whole one, which waits for Try Again (`wontStart`) with every song; separations take turns app-wide (`Turns`: `free`, `taken(waiting:)`), the model loading within a turn, so once | `SeparationModel.State`, `SeparationModel.Turns` (Pipeline) | `SeparationModelTests`, `SeparationModelLoadTests`, `DownloadPaceTests`, `ImportRunnerModelTests`, `SeparatorUITests` |
| Export sheet and run | the sheet `open`, `closed` or `putAway`, on `choosing`, `exporting(progress)`, `stopping(progress)` until the mix in hand is made, or `finished(ExportReport, mixes:)`; closed, it keeps what it last showed; Export is refused off the choices, closing while an export runs or stops (Stop is the way out); opening it while one runs shows it, and progress or an end with none running changes nothing. While it works, an export or a copy of its mixes running or stopping (`isWorking`), the sheet refuses Quit, as a sheet does on a Mac, and so does every other window's export sheet (`QuitSaves.anExportWorks`), as a refused Quit closes the sheets that don't refuse it, unasked; otherwise Quit puts it away (`putAway()`, from the sheet's binding, as only Quit closes it there; its buttons call `close()`), and a Quit answered to stay brings it back as it was (`bringBack()`, from `QuitSaves.mayQuit`). The runner exports the songs in turn, a song's failure listed, named by its cause, while the rest go on | `ExportRun`, `ExportRun.Sheet`, `ExportRunner` (Pipeline); `ExportModel` (app) keeps the choices, and its sheet tells AppKit whether it blocks Quit | `ExportRunTests`, `ExportRunQuitTests`, `ExportRunnerTests`, `ExportUITests`, `QuitUITests` |
| Leaving the library | `beforeEnding`, then `afterEnding(accepted:)`, for quitting or choosing another library alike: it saves what waits and tries failed saves again, then asks as things are, choosing another library asking too about the session or take it would end, and an export it would stop, which Quit never meets, as the export's sheet refuses Quit while it works; once leaving has ended and saved those, it asks again only about a loss beyond what the person accepted, each failed save known as itself through every try, and each take still being saved by its save, which a take that then fails keeps (a second take of a song is another, counted in the words), whatever its words now, staying no longer offered. In each phase Try Again or Wait asks afresh, until nothing needs asking or the person answers | `LeavingQuestion` with its `Phase` (Library); `QuitSaves.mayLeave` (app) carries it out | `QuitQuestionTests`, `QuitProblemsTests`, `LibrarySwitchQuestionTests`, `LibraryWindowUITests` |
| The window's sheets | no enum: whether the key window shows a sheet, and whether one window does, each a Bool followed from AppKit's sheet and key-window notifications, as AppKit holds the sheets; a command that would show a second is dimmed, and a question asked with nothing done in a window waits for that window's sheet to close | `SheetInFront`, `SheetInWindow` (app) | `ExportUITests` |
| Player load | loading, `ready(player)`, `failed(reason)`; a player exactly while ready | `PlayerModel.Phase` (app) | `PlayerUITests` |
| Tuner | `closed(lastFailure: failure?)`, `starting(screens:, lastFailure: failure?)`, `listening(screens:, reading:)`, `unavailable(screens:, failure)`; the screens open share one input, started once by the first to open and stopped as the last closes, and a start answered after another or after the last closed goes no further; its device changing under it (an interface plugged in or out) takes a heard input, or one with no input, back to `starting` to listen on the device there is now, ending heard or `unavailable` | `TunerListening` (Tuner), `TunerModel.listening` (app) | `TunerListeningTests`, `TunerInputTests`, `TunerUITests` |
| Who's practicing | `idle(practicing:)`, `switching(from:to:at: stopping \| saving \| closing \| building)`; a choice is refused while a session holds who's practicing (`SessionHold`, read from the windows as they are), during a switch, and for whoever practices; every window and app-wide part stops, then saves, then closes, before any builds for the one chosen, who practices from `building` on | `PersonSwitch`, `PersonSwitcher`, `PreferencesModel` (Journal), `PeopleModel`, `WindowModels`, `PersonModels` (app) | `PersonSwitchTests`, `PersonSwitcherTests`, `PreferencesModelTests`, `PersonSwitchUITests`, `PersonPreferencesUITests`, `WhoIsPracticingUITests`, `PeopleUITests`, `SettingsUITests`, `LaunchTunerUITests` |
| A person's settings, as a model holds them | `unbound`, `bound(journal, problems)` for no one, `practicing(person, journal, problems)`; a journal bound as it opens and let go as it closes, the switch building it for someone or no one; only `practicing` reads theirs and can change them, and no one, or a read that failed, shows the defaults, never the last person's | `SettingsBinding`, `PreferencesModel` (Journal), `PedalsModel` (app) | `SettingsBindingTests`, `PreferencesModelTests` |
| A person's practice history, as this build works it out | no enum while their derived rows were built with this build's folds and rules (`Journal.derivedFactsAreCurrent(for:)`); else `rebuilding(Progress)` from the moment they're chosen, every derived read of theirs refused meanwhile (`derivedFactsUpdating`) and each page that reads one saying how far it has come, then current, or `failed` until Try Again begins it again from the beginning; a switch away or their removal stops it, and the next choice of them begins it again | `DerivedFacts.State`, `Journal.rebuildDerivedFacts(for:sessionsASlice:between:progress:)` (Journal), `PracticeHistoryUpdate` (app) | `DerivedFactsRebuildTests`, `DerivedFactsFingerprintTests`, `PracticeHistoryUpdateUITests` |
| Launch tuner | `notShown`, `showing`, `sayingWhereToTurnItBackOn`, `left(toPlay(recordsTheGuitarTuned:) \| forAScreen)`; any screen chosen leaves it, and a button off it throws; whether the guitar counts as tuned, from the last string heard, is `LaunchTuning` | `LaunchTunerScreen`, `LaunchTuning` (Tuner), `MainWindow` (app) | `LaunchTunerScreenTests`, `LaunchTuningTests`, `LaunchTunerUITests` |
| Song Tempo's choice | the correction chosen and the person's own tempo, beside the field: `closed`, `opening(Opening)` with the digits pressed so far, `typing(Typing)` with what Escape puts back and what is typed (`aTempo`, `noTempo`, `refused(Refusal)`); the field reads the text (`TempoField.number(in:)`), so words never reach `TempoChoice`, which takes a number (`choose(bpm:in:)`) | `TempoChoice` (SongTempo), `TempoSheet`, `TempoField` (app) | `TempoChoiceTests`, `TempoChoiceUITests`, `TempoUITests` |
| The step's song as played | `nothing`, `player(playing)`, `click(playing)` showing it, and what the last player to close on the step showed and played; a run marked anywhere is credited from the player showing, else the click in place of the song's tracks, else the closed player, with what every player of the step played since the last run (`PlayedSinceLastRun.followed(by:)`), and the coach reads the song so; the window tells the session of its player on every screen (`SessionPresentation`), and a step change keeps the closed player's showing for coming back but drops the click's | `StepPlaying` (Practice), `SessionModel.stepPlaying` (app) | `StepPlayingTests`, `PlayedSinceLastRunTests`, `SessionFlowUITests`, `SessionBarUITests`, `ReviewElsewhereUITests` |
| The step's song playable | `noSong`, `playable`, `couldNotOpen`, `withClick(click)`, `gone`, answered afresh for each step from the library's songs with their tracks (kept current on every screen, as the window tells the session the library changed: `libraryChanged`), those a player couldn't open, and those played with the click; the click stands in only for tracks gone, on a step that counts runs; a song that can't play takes no runs, so neither its coach nor the bar asks for one or shows a count, a review's loop, the part missed most or advice to play (`SessionModel.asksForRuns`), though what was played stays, and its coach offers no help | `SongsPlayable` (Practice), `SessionModel.songsPlayable` (app) | `SongsPlayableTests`, `CoachUITests`, `ReviewUITests`, `SessionFlowUITests`, `SessionBarUITests`, `ClickUITests`, `LongPlanUITests` |
| Step set-ups | which set-ups each step has had once, as a player first showed its song: the song set to its left-off tempo (worked out as `SessionModel.leftOffBPM`, set by the window's `LoadsTheLeftOffTempo` once the song's full speed is known), and the cold run set up to count; kept for the session, so what the person changes after stays on coming back to the song or the step | `StepSetUps` (Practice), `SessionModel.stepSetUps` (app) | `StepSetUpsTests`, `SessionFlowUITests`, `ColdRunUITests` |
| A step's set-up for its test | per step, what the set-up for the run that tests the song still holds (`TestSetUp`: Key at the band's key, the song's guitar off, the band heard), and Key's move (`KeyMove`) to give back; applied to every player showing the step's song, the person's changes followed (a control changed ends its part), dropped from the player as the step stops being current, and dropped for good as its run is marked; never saved, so the person's own Key and mix come back with nothing to write. The player plays it as `RunMix.guitarOffForTheTest(bandHeard:)` over its saved mix, and keeps the person's own Key to save in place of the one heard | `TestSetUps` (Practice), `RunMix` (AudioEngine), `SessionModel.testSetUps`, `PlayerModel.keptKey` (app) | `TestSetUpsTests`, `KeyMoveWordsTests`, `RunMixTests`, `ColdRunSetUpUITests`, `ColdRunUITests` |
| The window's sidebar in a session | `persons`, `putAway(restoring:)` the person's columns; the session needs the window's width for the person's own choices on its screen (`SessionRoom`: Focus, and the mixer kept open, neither counted off Today, nor whether the step's player shows the mixer); either turning on puts the sidebar away, even beside the other, keeping the person's columns, and both off gives them back; a sidebar the person shows meanwhile is theirs until a reason turns on again | `SidebarHold`, `SessionRoom` (Practice), `SidebarGivesWay` (app) | `SidebarHoldTests`, `MixerUITests` |
| Recording along | `waiting(off \| arming \| armed)`, `take(pass:)`, `run(pass:)`, what playing records, the run's take (`RunTake`) also waiting while paused; a take ends as its pass is over (`LoopEnding`): at the loop's end as the loop moves on from it, where the song is as a seek or a new loop counts the passes again | `RecordingAlong` (AudioEngine), within `SongPlayback` | `RecordingAlongTests` |
| Play along | `stopped`, `playing`, `couldNotStart`, one value so a failure never shows while it plays; any state leads to any other, so the model sets it, a start reaching the output playing and one failing saying so | `PlayAlongState` (AudioEngine), `PlayAlongModel.state` (app) | `PlayUITests`, `CantPlayUITests` |
| Sound file playing | `stopped`, `playing(sound)`; a sound's end stops it unless another started since | `SoundPlayback` (Audio) | `SoundPlaybackTests` |
| A reference tone's voice | `silent`, `ringing(sound)`, `dying(sound, step:)` on the render thread, four voices; a new sound rings in a silent voice, else the one dying longest, as every ringing voice starts dying away over 50 ms; Stop lets them all die away; a voice already dying goes on from where it was | `ToneVoices.Voice`, `ToneShared` (AudioEngine) | `ReferenceToneTests`, `ToneRenderThreadTests` |
| Looper | `empty`, `armed`, `recording`, `looping` on the render thread; `off`, `stopped` out of the rig with its layers kept until Clear, an overdub Stop ended among them (as a hardware looper's Stop keeps its loop), or `engaged(droppedLayer:rigStopsSeen:)` in the rig, whose state says whether it plays or waits, and why (`LooperModel.power`, read, never kept), the rig tells the looper as it stops its engine (`RigPlayer.stop()`), so the render thread leaves out the layer armed or recording before the engine runs again; the model follows the rig while the looper is in it, counting its stops (`PlayModel.stops`), only to say so | `LoopTrack.Phase`, `LooperEngagement` (AudioEngine), `LooperModel` (app) | `LoopTrackTests`, `LooperEngagementTests`, `LooperUITests` |
| What plays the looper | made at the input's rate, which it records at one for one, and made anew where the input meets it at another (`LooperFit`); `rig(RigLooper)`, the rig's engine rendering it and telling it of each stop; `offline(LoopTrack, stopsTaken:)`, under UI test, a track the model renders as it polls, taking up the rig's stops itself; kept, with its layers, while the looper is stopped, and none while it is off | `LooperModel.BackEnd` (app), `LooperFit` (AudioEngine) | `RigLooperTests`, `LooperFitTests`; `LooperUITests` drive only the offline one |
| Metronome | `stopped`, `running`, `leadingIn(by:, thenRunning:)`, a lead-in counting by the settings it began with; Start or Stop in a lead-in changes only what follows it | `ClickState` (Metronome) | `ClickStateTests` |
| Whose the metronome's click is | `kept(person \| step)`, `lent(person \| step)` to a sound that clicks the beat itself; a step's is the one it started, which the steps' end stops | `MetronomeOwner` (Metronome), `MetronomeModel` (app) | `MetronomeOwnerTests` |
| Click hand-off | `metronome(isRunning:)`, `stepsClick(bpm:, isRunning:)`, `metronomeBesideASongWithoutBeats(isRunning:)`, `songPlaying(clickIsOn:)`, `songPaused(off \| on \| playsOn)`, `metronomeBesideASongWithBeats`, `songPlayingInAStep(bpm:, clickIsOn:, stepClickIsOn:)`, read afresh from the song beside the click, the metronome and the step's tempo (`StepTime`); a press (the bar's, ⌘K or the Metronome window's), the song's click switched, a step beginning (even at the last one's tempo), its tempo changing or the steps ending, each told by the session (`StepClick`: a step's beginning from `go(to:)` and the end of its init, a tempo changing within it where the session changes it and as the step's `ScaleModel` tells it), a sound giving the click back (`clickAskedFor`), or the song starting to play returns the changes that carry it out; the song's own click is held silent while the metronome clicks, so two are never heard | `ClickHandOff`, carried out by `ClickOwners`, `SongsBeside`, `OwnClickHeard`, and `SongClickTryout` for Song Tempo (Metronome); `Click`, `MetronomeModel`, `StepClick` (app) | `ClickHandOffTests`, `ClickHandOffSequenceTests`, `ClickOwnersTwoWindowsTests`, `SongsBesideTests`, `OwnClickHeardTests`, `SongClickTryoutTests`, `ClickUITests`, `TwoWindowClickUITests`, `TempoClickUITests` |
| Song's own click | on or off, with the level it plays at kept while off and saved with the song; turned on or off, played on or held only by the hand-off's steps (`SongClickStep`, made only in Metronome), but for its level, the setup read beside the song, and the song's own events carrying the click played on along | `SongClickSetting` (AudioEngine); `SongClickModel` (app) | `SongClickSettingTests`, `SongSettingsTests` |
| Song's click played on while paused | `notPlayedOn`, `playingOn`, `handingOver` after Play until the player reports the click played on no longer heard, the song's own click taking over (`PracticePlayer.isClickPlayedOnHeard`), `stoppedAtPlay` (held, or counted in), kept once on the main actor in the song's click's state (`SongClickState`), where the beat lights count it and the player's `isClickPlayedOn` is set from it; `silent`, `clicking`, `songWaiting` on the render thread | `PlayedOnCount`, `SongClickState`, `ClickPlayedOn` (AudioEngine); `SongClickModel` (app) | `PlayedOnCountTests`, `SongClickStateTests`, `ClickPlayedOnTests`, `RunInputUITests` |
| Reply as written | comments by subject (`allTheDays`, `session`, `day`), goals and marks, each keeping the identity it was first written with, so a reply sent again is taken in once and its latest edit wins; what was taken out since goes back out (`takenBack`); kept as sent between openings (`ReplyDrafts`) | `ReplyDraft`, `ReplyDrafts` (Reports) | `ReplyDraftTests`, `ReplyDraftsTests`, `ReplyTakeBackTests`, `ReplyTests` |
| Report review window | `reading`, `unreadable(notUnderstood \| notOpened)`, `reviewing(report, draft)`; the reply as written exists only beside the report it answers | `ReviewModel.State` (Reports) | `ReviewModelTests`, `ReportReviewUITests`, `ReportsUITests` |
| Review window's copies of the reply | the copy sent: `notReadYet`, `kept(reply)`, `unreadable`, `damaged(keptAs:)`, `newerVersion`, `notKept(reply)`, `notKeptOverUnreadable(reply)`; the copy written here, over the one written before: `notReadYet`, `unreadable` (nothing written over it yet), `waitingOverUnreadable(keep:)`, `notKeptOverUnreadable`, then `kept(over:)`, `waiting(keep:over:)` or `notKept(over:)`, each over what's said of the one before (`WrittenHere.Before`: `nothingToSay`, `damaged(keptAs:)`, `newerVersion`); each is driven by events, refusing none, and reads only while it `awaitsRead`, so a read never replaces what is written; a copy that couldn't be read is set aside, dated, before one is kept over it, unless it reads by then as a newer version's, which is never moved nor kept over (`foundANewerVersion()`), and one a keep finds unreadable, though the window read it, is set aside first by Try Again, unless the window read it as a newer version's (`foundUnreadable`); the keep waiting its half second lives in the waiting states, handed back to be cancelled; what the window and Quit say (`sentProblem`, `writtenProblem`, `writtenKeeping`) is worked out from them | `ReviewModel.SentCopy`, `ReviewModel.WrittenHere` (Reports), `ReplyCopyNotices`, `QuitSaves` (app) | `SentCopyTests`, `WrittenHereTests`, `ReviewTryAgainTests`, `ReviewKeepsWrittenTests`, `ReviewWrittenProblemTests`, `ReviewModelTests`, `ReviewsAtQuitTests`, `SentProblemTests`, `ReportReviewUITests`, `ReplyDraftUITests` |
| Tempo chart | the lines with a day in the range, and the line charted (wanted if it has a day in the range, else the most recent) with all it shows, from one read; choosing a line charts it from that read | `TempoChart` (Journal), `ProgressModel.tempo` (app) | `TempoChartTests`, `TempoChartUITests` |
| Share sheet's days | `reading`, then `read(DaysToShare, takeCount:)` or `unreadable`, made from a read by `DaysRead.read`; Share and Save stay on while the days are being read, then need a session, or a take the person lets go along, and are off while unreadable | `DaysRead`, `DaysToShare` (Reports) | `DaysToShareTests`, `ReportsUITests` |
| Sounds in turn | no enum: the task playing is the state; a new sequence or Stop ends the one playing | `SoundSequence` (Audio) | `SoundSequenceTests` |
| A song's sections, lyrics and chords, as a window holds them | `unread`, `read(value)`; a change to a value not read is refused (`NotRead`), so the little a window shows never replaces all the journal keeps, and a value read as none (a song with no lyrics) is read | `JournalRead` (Journal); `SectionLane`, `LyricsLane`, `ChordLane`, `ChordStepModel` (app) | `JournalReadTests` |
| Card standings | `unread`, `read(standings)`; no answer moves a card while unread | `Leitner.Standings` (Practice) | `LeitnerTests` |
| Daily Quiz | `ready`, `asking(QuizRun, day:)`, `done(QuizResult)`; the run always has a question showing, each `waiting`, `answered(choice:right:seconds:)` or `left(seconds:)`; `answer` refuses an answered question or a choice it lacks, `next` an unanswered one and returns `asking` or `over`, and `leave` never refuses | `QuizRun`, `QuizResult` (Quiz), `QuizModel.Phase` (app) | `QuizRunTests`, `QuizResultTests`, `QuizUITests` |
| Flash card deal | `unread`, `empty`, `question(card)`, `answer(card)`, `allAsked(count:)`, at a position in the deck dealt on its day, with the card's place ("3 of 12"); Show Answer turns a question, an answer gives way to the next question or, after a deck's last card, to its end, and A Fifth Up starts again as the page turns | `CardDeal` (Practice), `LearnModel.deal` (app) | `CardDealTests`, `UnreadCardsTests`, `FlashCardUITests` |

## Decisions and their evidence

- **Native Swift, not a web view**: playback, recording input, MIDI and a
  single downloadable app are all first-class on the platform.
- **Separation on Core AI**: matches Python Demucs at 55–123 dB SDR and runs
  about 7× faster on the GPU; its CPU backend currently crashes in macOS, so
  CPU-only mode waits for a fix. See `spikes/separation-compare/REPORT.md`.
- **Signalsmith Stretch**: best spectral fidelity of the three engines
  measured, and MIT, which keeps the app MIT. See
  `spikes/stretch-compare/REPORT.md`.
- **LAME, its own dynamic library, called through Swift's C import**: MP3
  export calls LAME's functions directly, checked by the compiler, while
  LAME (LGPL) stays a separate library the person can replace. It is a
  package of its own, `Packages/LAME`, because SwiftPM and Xcode both link
  another package's dynamic product as a library; a target of
  PracticeKit's own that depended on LAME's would take LAME's code in.
  Tried and left: a module map's `link`, which Xcode can't follow to
  `LAME.framework`; LAME's C target in PracticeKit beside the product,
  whose code SwiftPM links statically into the tests and which Xcode
  splits into a framework of its own; a target naming its own package's
  product, which SwiftPM refuses; and a prebuilt XCFramework, which would
  need building before any package resolves.
- **LAME's FFTs on Accelerate, not its `fft.c`**: `fft.c` grants no license
  and says it may fall under the GPL, which the app can't hold, nor could
  a Mac App Store build. `Packages/LAME/AccelerateFFT` implements its header
  on vDSP instead, a change to LAME under the LGPL, and the app doesn't
  build `fft.c`
  ([#564](https://github.com/jacob-delgado/practicekit/issues/564)). The
  two agree to within float rounding, and vDSP is the closer to the exact
  transform; an encode takes no longer. Only LAME's tests use `fft.c`,
  holding both to the exact transform.
