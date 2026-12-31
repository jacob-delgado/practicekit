# Journal (`Sources/Journal/`)

The person's practice as kept: SwiftData models in one schema,
the writes that change them and the reads a screen works from. The package's `CLAUDE.md` still
applies; this names the state worked out here, so a change to it
starts from its type and its tests. ARCHITECTURE.md, *State machines*,
maps the rest.

## The schema

- **One `Schema`, no migrations, before 1.0** (`Shape/Journal+Schema.swift`):
  every model is listed in `Journal.schema`, and until 1.0 a journal of
  another shape is never migrated, but set aside. At 1.0 a migration
  replaces that (docs/data-model.md, *How the shape changes*). A new
  model goes in that list.
- **A change of shape is a diff.** Run `just journal-shape` after
  changing a model, and commit `Tests/JournalTests/Shape/journal.shape.txt`
  and `journal.versions.txt` with it; `JournalShapeTests` fails until
  they match. A version's entry follows the code until it reaches main;
  there it is frozen, and `just lint` (`scripts/check-journal-versions.sh`)
  refuses a change to it but a raw value added. So, before 1.0, raise
  `Journal.schemaVersion` when the listing's fingerprint changes, or a
  stored enum loses or renames a raw value, at a version on main, put
  back main's entry, and run `just journal-shape` again. A column that
  stores an enum's raw value is a string named `…Value` and goes in
  `storedEnumColumns` by its key path and enum, so the listing shows its
  values and an open checks them (`JournalShapeTests` finds one left
  out). A rank kept as its number (`QuizAnswer.rank`,
  `QuizDayStanding.best`) goes there too, each number listed with its
  case (`1=beginner`), so a case renumbered is a raw value lost.
- **A column is a plain value**: `Bool`, `Int`, `Double`, `String`,
  `Date`, `UUID`, `Data` and the like, optional or in an array, never a
  struct SwiftData encodes. The listing names such a struct alone, so a
  change inside it would leave the fingerprint, and the journal would
  meet a store it can't read instead of starting fresh
  (`JournalShapeTests.everyColumnIsAPlainValue`).
- **A song is its `SongRecord`, named by `SongID`** (`Songs/SongRecord.swift`).
  Only an import inserts one (`begin(_:)`, `Songs/Journal+SongLifecycle.swift`),
  refusing a song it has, so there is one per song; it is `importing`
  until its folder is in, then `ready`. Add Again inserts one too, for a
  folder in the library it has no record of (`syncSongs` names them),
  `ready` at once, as its folder is in already, and leaves a song it has
  as it is (`addAgain(_:tab:at:)`). Move to Trash makes a ready record
  `inTrash(at:)`, the state carrying where its folder went (kept as
  `trashedPath`, which only the state sets), and Put Back
  `ready` again (`moveToTrash(_:to:at:)`, `putBack(_:at:)`); each is
  written after its folder moved, in the same main-actor turn. A read
  of the library notes one in the Trash too, in a later turn: a ready
  song whose folder its scan didn't find and the Trash holds, unchanged
  since the scan began, as a crash between a move and its note, or
  Finder's Move to Trash, leaves it (`songsListed`,
  `noteFoundInTrash`, `Songs/Journal+Trash.swift`). It dates the note
  by when the disk says the folder went there, never before the record
  last changed; on a disk that keeps no such date, by the read, and
  the journal knows the song as found, not moved, only while it stays
  open (`songsFoundInTrash`), as the record keeps no more than its
  state and when it changed. A write that names a song finds
  its record with `record(of:)`, which refuses one it doesn't know or
  that is still importing (`Failure.songUnknown`), so history names only
  songs listed; a read that only looks uses `existingRecord(of:)`. A
  ready record is never deleted; one importing is deleted only by
  `abandon(_:)`, as import settles a working folder its song never left,
  whatever asks and whenever, so it has no time to guard. A model links to its song one way, with
  no relationship back. The song's facts (title, tags, length, tuning,
  which tracks play) are its record's columns, read as `SongFacts`.
  `Songs/` holds the record, its way into the library and the Trash
  (`Journal+SongLifecycle.swift`, `Journal+Trash.swift`), its names and
  each person's progress; `Songs/Facts/` holds its facts, the columns'
  writes and the facts with rows of their own (sections, chords,
  lyrics), so a new song fact goes there.
- **Everything a person owns links to them one way** (songs' progress
  and setups, preferences, rigs, pedals, takes, play time, change drills,
  setlists, sessions, goals,
  card reviews, quiz days, scale progress, lesson days, Theory lessons
  done, reviewers' replies, day summaries and quiz questions' latest
  answers; `person: Person`, no inverse). They are found by a predicate
  on that link (`$0.person.persistentModelID == personID`). A one-way
  link to a song or a section is a record of what happened (`history`)
  or someone's current choice (`choice`: a rig's link to its section),
  and a song or section either names is retired, never deleted, but
  with a person removed (`OneWayLink.Role`). A sound device a person's
  preferences choose (`SoundDeviceRecord`) is the Mac's, kept only while
  a choice names it: the write that takes the last away deletes it, and
  so does the removal's statement on the person's preferences
  (`chooseSoundDevice`, `removePreferences`). A new model
  linked so joins `Journal.oneWayLinks` (`People/OneWayLink.swift`), which
  the removal reads, and is a `PersonsRow` (`People/PersonsRow.swift`),
  which the refusal of a row for someone being removed reads.
- **A row another holds in a list links back to it by a link never
  nil**, and the list cascades (a step's reps, a setlist's entries).
  A new model linked so is a `ChildRow` (`ChildRow.swift`), naming
  that link by its key path, as a write rolled back fetches the parent
  through it (*Writes and reads*).
  `everyRequiredLinkBackIsAChildRowsWhoseListCascades` checks each
  against the listing.
- **A read too long for one turn runs a few sessions at a time**
  (`Reads/Journal+LongRead.swift`; Progress's range of sessions, and
  its tempo lines' day summaries and the streak's practice days, a span
  of days a slice (`Reads/Journal+TempoChartRead.swift`,
  `Reads/Journal+PracticeDaysRead.swift`), and its flash card answers,
  quiz ratings and chord changes' minutes the same
  (`Reads/Journal+CardAnswersRead.swift`,
  `Reads/Journal+QuizRatingsRead.swift`,
  `Reads/Journal+ChangeHistoryRead.swift`); the Daily Quiz's earlier
  scores, which its streak counts, a span of days a slice
  (`Reads/Journal+QuizScoresRead.swift`); the Journal page's block, a
  few weeks a part; the player's time with its song, hundreds of
  sessions or plays a slice): in a throwaway
  `readingContext()`, made on the main actor for the read, that
  **never saves**. That is its whole conflict plan: a
  context that never saves can't overwrite anything. Each slice is
  fetched afresh, after a cursor on `startedAt`, with its steps and their
  reps in one more fetch, and its sessions let go before
  `await Task.yield()`, so no model is held across a yield and a row
  deleted between slices is never read; a caller copies values within the
  slice it is handed. A slice is sized by how long the last one took,
  aiming at 25 ms: a calendar month of daily practice took 63 ms a
  slice; sized so, two years of it read in slices of 25 ms median and
  36 ms at most. A long read ends when its task is cancelled, as a
  screen's newer read cancels its older one's, never by another read:
  two windows can show one person's screens, the same one or two, and
  read at once. The journal keeps every long read in flight, each with
  the person whose rows it reads: `beginRemoving` cancels that person's,
  and `continueRemoval` waits for a person's to end before deleting
  their rows. Another person's reads go on: they seek through their own
  person's link and never reach the rows deleted. Never a `@ModelActor` or a context
  off the main actor: one made from main-actor code ran on the main
  thread, and one off it crashed when the writing context deleted what it
  read. A slice fetches its own span's rows alone, never the history
  filtered after, and a test counts them (the `fetched:` overloads, kept
  to the package).
- **A run of writes too long for one turn is a long read too**
  (`writeAtLength(of:_:)`): a loop's runs marked as a section's, a span
  of days a write (`Sessions/Coverage/LoopSavedAsSection.swift`), each
  write sized to about 50 ms, yielding between them. A person's removal
  cancels and waits it out as it does a read, and leaving, Quit or
  another library chosen, waits for every one to end
  (`longWritesEnded()`), so none is left part-way, some days' runs the
  section's and the rest the loop's. One that failed part-way is begun
  again whole by Try Again or Quit, the days written marked again as
  they were.
- **A removal is many writes, never one big save**
  (`People/Journal+Removal.swift`): `beginRemoving(_:)` hides the person,
  and `continueRemoval()` deletes their rows a kind or a range at a time,
  then them; a write that adds a row of theirs meanwhile, a take's
  among them, is refused, and so is one that changes their setup of a
  song (`refuseChanges(of:)`); a take's Play Along and Delete are not,
  as the removal deletes its row anyway.
  The app carries a removal on at every open, once a window shows.
- **Models are read-only outside the journal.** A model a module or the
  app reads is a `@Model public final class`, the others internal; its
  stored attributes are `public internal(set)`, its to-manys internal (a
  sorted public read such as `orderedSteps` stands in), and
  `Journal.container` is internal. Every change goes through a `Journal`
  function, so a write's rules (the refusal, find-or-create) hold. Only
  this module and its tests import SwiftData or reach a model's own
  SwiftData members (SwiftLint `swiftdata_in_journal`).
- **docs/data-model.md changes with it**: a heading for each model, saying
  why it exists, and its faces, kept facts and files (a test checks the
  headings). A new column or model follows its *Where a new fact goes*
  (third normal form) and its rule for after 1.0, when the journal only
  grows.
- **Every rule the rows keep is in the invariant check**
  (`Invariants/`): a natural key, a list of positions, a one-way link (from
  `oneWayLinks`) or the columns of a face, each a fetch that counts the
  rows breaking it, with a line in docs/data-model.md under its name (a
  test checks). `invariantViolations()` and the counts tests read are the
  `JournalInvariants` SPI: tests import it, and in the app only
  `JournalRulesCheck`, the debug build's check at each open, of the rules
  that don't walk a history row by row (`openingInvariantViolations()`;
  a rule that does says `walksRows`) (SwiftLint
  `journal_invariants_spi`).

## Opening

- **A journal is kept in a folder of its own, or in memory**
  (`Journal.Storage`, `Store/Journal+Storage.swift`): the app's is
  `Journal/` in its Application Support folder; previews and unit tests
  use memory, and a test of opening a temporary folder.
- **An open never changes a store it can't use** (`Store/StoreFolder.swift`):
  FileManager checks of what stands in the folder's way first, then
  `journal.version` (`Store/VersionFile.swift`), so a newer journal is
  refused before anything else of it is touched, then the store's files
  checked, then a read-only open, which SwiftData refuses rather than
  migrate before 1.0, and in it a count of the rows holding a stored
  enum's raw value this build has no case for, refused as `newer` (only
  a newer build writes one, and Start Over would set aside a journal it
  reads; the quiz's topics and ranks, read unnamed, are let through;
  `NewerValueTests`), and only then the open that saves. The count runs
  only when the version file names another build's raw values, or none
  (`Shape/Journal+KnownValues.swift`): an open writes this build's
  fingerprint of them there before it returns, so before any row of
  its own, and while `journal.lock` keeps other copies out only this
  build writes under it, and only values it has. So a usual launch
  counts nothing, and the first after an update or a downgrade counts
  once (half a second on the timed decade, cold). Of this
  version, the read-only open decides, not the fingerprint, which is SwiftData's
  description of the schema on this Mac: one it reads as it is opens,
  and its version file is put right. Each refusal is a
  `Journal.OpenFailure` the app says in a sentence; one that stands in
  the folder's way (`Unavailability`) is also how a failed save is
  sorted (`Journal.whyUnavailable(in:)`). Shipped code reaches the store
  only through SwiftData and FileManager: no SQL, PRAGMA or Core Data.
- **A journal is set aside, never deleted** (`Store/SetAside.swift`):
  by Start Over (`Journal.startingNew(in:)`), or, before 1.0, as an open
  finds an earlier version, or another shape SwiftData can't read as it
  is. Two renames, the folder's name the marker of how far it got, so every
  folder open first finishes a setting aside a launch cut short; what is removed is only
  what an open began in a folder without a version file. Tests:
  `SettingAsideTests`, and `FullDiskTests` for a new journal with no
  room.
- **A journal that started afresh is said once**
  (`Store/StartedFreshNotices.swift`): an earlier version set aside
  beside the journal's folder, due until a flag for this
  `schemaVersion` says it was shown, as each change of shape sets
  another aside; a library keeping its own journal as builds before
  kept it, until one flag, of no version, says so, as the library keeps
  it. The flags are in the app's settings, and the notices they say
  were shown (`shownNotices`) are told again in full from the Help
  menu. Tests: `StartedFreshNoticesTests`.
- **A store's bytes can't show an open left it alone:** Core Data
  closes a store, and writes its log into it, when it chooses. A test
  checks what the open would have changed instead: the version file, and
  a store of another shape still reading as that shape
  (`JournalOpeningTests`).

## Writes and reads

- **One writing context.** The journal owns one `ModelContext(container)`,
  autosave off, for its life: never `container.mainContext`. A second
  context's save silently overwrites a property the first changed, so
  any other context needs a written conflict plan before it lands; the
  only one planned is a read context that never saves
  (`readingContext()`).
- **Every change goes through `write { }`,** which saves what its work
  changed, all of it or none. A write never calls another (an assertion
  says so): a change two writes share is a helper that changes without
  saving, as `changeStatus` serves both `setStatus` and `accept`.
- **What every window must hear, the journal says** once the write that
  made it is saved, through a hook its holder sets: a song's status,
  however changed, calls `onSongStatusChange`, so no caller can forget
  to tell the other windows. The hook runs once the write is over, its
  flag cleared, so a write its handler makes follows the one it heard,
  never runs within it, and says only its own change.
- **When a write fails.** A throw from its work undoes the work and is
  rethrown. A save the store refuses as invalid is undone and throws
  `Failure.notSaved`, and the journal carries on: SwiftData's
  `modelValidationFailure`, which a delete that leaves another row's
  required link empty throws (CI's 27.0.1, 27.3, the iOS 26.5
  simulator), or Cocoa's validation codes, 1550–1679, read as domain
  and code, which a required value or link found empty as the save
  checks each row throws (1570: a value on all three, a link on the
  simulator). No write leaves a required link empty, as every list a
  required link backs cascades, so `JournalSaveFailureTests` injects
  both, and `SwiftDataRollbackTests` has a store of its own throw
  SwiftData's. **Any other failed save closes the journal:** a context
  whose save failed on a full disk saves what it undid once there is
  room again (spike R5b), so the journal undoes the work, throws
  `Failure.closed` for that write and every write after, and calls
  `onClose` on the main actor's next turn, for its holder to open the
  journal afresh. Nothing is reloaded in place. `FullDiskTests` proves
  it on a real disk image (`just test-disk-images`, which `just check`
  runs).
- **A take's row waits for a journal that can't take it**
  (`Takes/TakeRows.swift`). Its sound is saved first, then its row,
  through `TakeRows`, which the app's host keeps across journals:
  while the journal is closed, or closes as it fails to save the row,
  the row waits there, outside `JournalState`, and is written once
  another opens, one a write, its sound found or not: one on a drive
  not connected is listed as missing, never let go for good. One for
  someone removed is refused and its sound deleted; one whose song or
  recorder the journal opened doesn't know, as a new journal knows
  neither, is let go, its sound kept, and named for the banner to say
  (`writeWaiting()`), as is one saved after such a journal opened
  (`save(_:)`'s `.notKept`). One whose song went to the Trash as it was
  recorded waits in memory (`waitingForSongs`) and is written once the
  song is back (`Journal.onSongsBack`), put back or found by a read of
  the library. Quit asks about the rows still waiting, and about those
  waiting for a song only while the Trash still holds its folder
  (`waitingForSongsStillInTheTrash()`): one emptied from the Trash is
  gone for good, its sound with it. Choosing another library doesn't
  ask about those waiting for a song, as they wait on while the app
  runs. Tests: `TakeRowsTests`.
- **A take's delete, and its Undo, keep every recording listed**
  (`Takes/TakeDeletion.swift`): the sound goes to the Trash, or for
  good on a drive without one, before the row, and comes back after it;
  a row the journal refuses gets its sound back, and a sound the Trash
  lost takes its row back out. The file moves are the app's
  `TakeFiles`, passed in. Tests: `TakeDeletionTests`.
- **A write that sets a column of a list's holder never both deletes
  from that list and inserts into it.** On CI's macOS 27.0.1,
  SwiftData's rollback of such a write traps putting the deleted row
  back, casting the list's saved value, still unread, to the list's
  type (`DefaultStoreSnapshotValueFuture` to `Array<StemStrip>`). It
  trapped for a column set before the rows changed, even to the value
  it had, with the list set again or not, for a setup's strips and
  chord shapes, a setlist's entries and a song's chords; rows only
  deleted or only inserted, or deleted and inserted with no column of
  the holder set first, rolled back. So such a write gives a row it
  would delete to a row it would insert, and deletes or inserts only
  the rest, as Song Setup's write gives a stem's strip to another stem
  (`keepStrips`). Nothing in the rollback held: fetching the holder
  first, its list prefetched or not, deleting the inserts first and
  `processPendingChanges()` still trapped on 27.0.1, and inserting the
  deleted rows again, which SwiftData documents nowhere, rolled back on
  27.0.1 and 27.3 but left the row put back refused the next time it
  changed on the iOS 26.5 simulator. Setting the columns after the rows
  meets another defect, on 27.3 and 27.0.1: a strip deleted, the
  setup's strips set again, and the write rolled back, with no column
  of the setup set before the delete, left the strip put back refused
  as invalid (`modelValidationFailure`) the next time it alone changed;
  the real writes measured (Song Setup's, chord shapes', rigs', a
  song's sections, chords and timeline) didn't. A write that deletes or
  inserts a child row has a test of it refused, which CI's unit job
  runs on 27.0.x.
- **A write rolled back fetches the parents of its child rows**
  (`rollBack()`, `ChildRow.swift`). On macOS 27.0.x, SwiftData's
  rollback leaves a row the write inserted in the list of the row it
  links back to, when that link is never nil (every `ChildRow`: a
  session's steps and help, a step's reps, a rep's run through, a
  setlist's entries, a quiz's answers and standings, a card review's
  answers, a scale's passes and cold runs, a song's sections, chords,
  timeline and lyrics, a setup's strips, chord shapes and section
  rigs), in no context, or, for a rep's run through, as
  another instance in this one, where 27.3's takes it out. A read of
  the list in hand finds it, and the next save that changes the parent
  stores it, its values reset where each has a default, or is refused
  for one that has none (1570). A fetch of the parent returns the same
  instance with its list mended, so `rollBack()` reads the parent of
  each row in `insertedModelsArray` and `deletedModelsArray`, and each
  model in `changedModelsArray` or `deletedModelsArray` that holds such
  rows, before `context.rollback()`, as a rolled-back rating's link to
  its rep traps after, and fetches each by its id after. The deletes'
  parents are fetched as well, though on each system measured the
  rollback alone put a deleted row back in its list. It is the
  journal's only rollback. A fetch that throws closes the journal,
  and so does a parent the fetch didn't mend: SwiftData documents no
  mend, so after each fetch the rollback checks that it returned the
  parent in hand, whose rows of that kind are all saved ones
  (`HeldParent`). A fetch that finds no parent, deleted meanwhile,
  leaves nothing to mend. The changed and deleted models are read for a
  child row the write inserted and then deleted: once its pending
  changes are processed, as every save and the Debug build's check
  before it do, such a row is in neither array, yet 27.0.1's rollback
  puts it back in its parent's list in hand, and only the parent's
  change names it, or the parent's delete where the write deleted the
  parent and the row went with it. No write does either today, each
  deleting only rows it read before its inserts; the fetch, not a rule,
  keeps a later one safe. Nothing else
  held on CI's 27.0.1: deleting the inserts first,
  `processPendingChanges()`, a second rollback, `model(for:)` and a
  fetch of the rows all left them. A
  model linked back so is a `ChildRow` (*The schema*), and a reader
  walks its parent's list plainly.
- **Durability, as SwiftData leaves it.** A save is all or nothing. A
  save that never returned (a crash, a quit) may still be in the store:
  after a crash, read, don't assume. A power cut can roll back the last
  few seconds of saves, and SwiftData has no setting for that.
- **Each context holds as little as it can.** Every save costs time for
  each model the context keeps alive (about 0.6 µs each), so a named
  query returns values, not models, and no caller keeps arrays of
  models; a read of more than about a thousand rows runs in a throwaway
  read context that never saves.
- **Each screen's reads are timed, as a screen waits for them:** `just
  journal-timings` (`Tests/JournalTimingsTests`) seeds a decade once per
  journal shape and seed version (`TimingSeed.version`, raised with
  any change to what it writes), in one time zone: four people and 300
  songs, one person on a single song for their last 1,000 days, another
  on short plans that review nothing. It then times what each screen
  reads in a release build, each run on a fresh APFS clone of the seed:
  cold (a fresh context on a cold file, as the day's first launch), then
  warm (the same context), with the write after it; the least and the
  median, and the load. The open is timed too, cold: the first after
  another build kept the journal, which counts each stored enum's
  column for values of a newer build, every other, which doesn't, and
  the count alone. A
  screen's main-actor waits, its longest turn and the write after it,
  each aim at 50 ms or less for that person; the table flags each over
  it. A screen whose reads change changes there too, so the table stays
  the app's. So does a write that folds days afresh as it saves (a session's end, a loop saved as a section,
  the update of a person's practice history, each turn of it), as it
  waits there as long as a read.
- **No predicate crosses an optional to-one partway along a key path.**
  `$0.step.session.song` makes Core Data join the whole path with
  `LEFT OUTER JOIN` and scan the base table, growing with the whole
  household's history.
- **Comparing an optional link is never an index seek; it is a scan**,
  on the fetched entity itself too (`$0.reviewedSong?.persistentModelID
  == recordID`), in every form SwiftData takes (`?.`, `flatMap`,
  `contains`, the linked row's own `id`): the store reads every row of
  the table, the whole household's. On the timed decade it took 2.5 ms
  warm where a required link's seek took 0.05, and about 57 ms on a cold
  file. So an optional link filters and never finds: let a required
  link's index (the person, the session) or an indexed attribute find
  the rows, and test the optional link beside it, where it costs nothing
  (`$0.reviewedSong != nil` after a seek on the session). Never loop a
  fetch by an optional link over many rows. A nil test beside a joined
  term can cost a scan as well (`$0.part == nil` beside
  `steps.contains($0.rep.step…)` went from 0.15 to 6.9 ms): time it.
- **A link is compared only with its own model's ids.** Every
  `persistentModelID` is a `PersistentIdentifier`, so comparing a
  `SectionRecord` link with a `SongRecord`'s id compiles, and matches
  unrelated rows that share its row number. Take the id from a row of
  the type the link points at.
- **An optional link or column in a predicate is chained**
  (`$0.song?.persistentModelID == recordID`), never unwrapped with `!`,
  which swift-format refuses, and never `if let` or `??`, which SwiftData
  can't translate. A row whose link is nil fails the test, as SQL's NULL
  does. Every predicate has a test that runs it with such a row beside.
- **In a write, a fetch drops the links to the write's own inserts**, on
  macOS 27.0.x: a fetch in the writing context that returns a row,
  itself or through a prefetch, drops that row's links to rows inserted
  in the same write, from the object in hand too. So a fold in a write
  reads a session the write grew (a step, a rep or a run through
  inserted into it) as it is in hand, and fetches only the others
  (`sessionsGrownInThisWrite()`), and nothing in that write fetches the
  session or its rows before the fold. A write that links a row it
  changes to one it inserts, as saving a loop and marking its runs in
  one write would, reads that row in hand as well. CI's 27.0.1 showed
  it, and the iOS 26.5 simulator; 27.3 keeps the links.
- **What macOS 27.0.x's SwiftData does is tested where it shows:** CI's
  unit job is the 27.0.x check, on 27.0.x, CI's runner today; it warns
  once its image moves past it, and 27.1 and 27.2 are untested. This
  Mac's 27.3 passes with or without the rules here. The iOS 26.5
  simulator shows the defects, but not always how 27.0.x takes a fix: a
  rollback that deleted the write's inserts first cleared every
  leftover there and none on CI's 27.0.1, while the parents' fetch
  matched 27.0.1 case for case. It also leaves a rolled-back row whose
  link back is optional, which 27.0.1 takes out. So the simulator can
  show a defect, and only CI shows that a fix holds. Before pushing a
  journal change, run `just journal-on-ios-simulator`: it builds
  `JournalTests` for the simulator in a package in `tmp/` that links
  the checkout's sources and tests, runs them on a device of the iOS
  26.5 runtime, and passes when only the tests the simulator can't pass
  fail. `scripts/journal-on-ios-simulator.txt` lists what it can't do,
  each with why: `FullDiskTests` (a `Process`) and
  `DerivedFactsFingerprintTests` (exit tests) don't build there, and
  `aChangeThatFailedToSaveIsUndone` fails (the simulator's rollback
  keeps a changed value in hand, which 27.0.1's undoes). A listed test
  that passes fails the run, so the list keeps up with the simulator.

## Derived data

`SongDaySummary` and `SectionDaySummary`, `SongProgress`'s review
columns (`lastWholeReviewAt`, `wholeReviewsStoppedInARow`),
`QuizDayStanding` with `QuizDay`'s answer counts (`namedAnswerCount`,
`rightAnswerCount`), and `QuizQuestionSummary`
(`Derived/`) are derived: copies kept current so a screen reads a few
rows instead of a history.

- Each is computed by one fold over value copies of the stored fields
  of ended sessions and ended quizzes: `DaySummaryFold` over
  `SessionFacts` and `RunFacts`, `ReviewFold` over `RunFacts`
  (`Sessions/Folds/`), `QuizStandingsFold` over `AnswerFacts`
  (`Skills/`). The adapter that copies them makes no decision: every
  rule, down to what an unmeasured speed means, is in a fold. A fold is
  total: no `throws`, no preconditions, no `Calendar`, no section
  names.
- Their columns are `private(set)`. Only `apply(_:)` sets them, and only
  the recomputes call it: `rederive(_:on:)` for the summaries
  (`rederiveFromSaved` in a rebuild);
  `countReviews(endedWith:)`, which counts a song's reviews on from what
  its progress keeps as a session ends, and `refreshReviewFacts`, which
  counts them from scratch where that can't be done
  (`forgetReviewFacts` and `countReviews(on:for:)` in a rebuild); and
  `rederiveQuiz(_:from:)`, which folds each ended quiz day from the one
  touched through the newest on the end of the day before, and keeps
  each question's latest answer. And the rebuild, below.
- **A write that touches an ended session or an ended quiz calls its
  recompute itself, in the same `write {}`.** Add the write to
  data-model.md's derived-data table. Debug builds fail a write that
  changed an input without it (`Failure.derivedFactsNotKept`): before
  saving, each day, song and quiz day the write's inserted, changed and
  deleted rows are inputs of is folded afresh, the context's pending
  changes processed so a deleted row leaves the relationships that list
  it, and compared with what is kept. The check leaves out anyone being
  removed, and anyone whose rows aren't current
  (`derivedFactsAreCurrent(for:)`), whether or not a rebuild of theirs
  is under way: a rebuild leaves their later quiz days on the earlier
  folds until its slice reaches them.
- **Two answers at one place** (the same `order` on one quiz day, which
  the app never writes and the order rule flags) are taken in the order
  of their stored values: order, question, topic, rank, outcome. A
  fetch returns them in no fixed order, and the app writes unique
  orders, so this equals the shipped planner.
- **Recomputes upsert by key, and delete extra rows one by one.**
  `context.delete(model:where:)` commits at once, a rollback doesn't
  undo it, and it misses rows inserted earlier in the same write. Only
  person removal may use it.
- Group sessions, reps and counted plays by their `day`, never by
  `calendar.startOfDay` of a time.
- **The folds have a fingerprint** (`Derived/Rebuild/`):
  `Journal.derivedFactsFingerprint`, SHA-256 over the rules
  (`PracticeMethod.cleanInARow`, `fullSpeed`), `derivedRowsRevision`,
  the layout of the rows the outputs are kept in (`derivedRowsLayout`:
  the derived models' and columns' lines of `journal.shape.txt`) and
  each fold's output over `GoldenHistory`, a history written in the
  source with fixed ids and moments, each keyed collection sorted, each
  double to a billionth and every field written (`FingerprintBytesTests`
  counts them). Each `Person` keeps the fingerprint their rows were built
  with; `addPerson` keeps the current one. While a person's differs,
  every derived read of theirs throws `Failure.derivedFactsUpdating`,
  and the app runs `rebuildDerivedFacts(for:)`: a turn for its setup's
  reads, then their days a slice of whole days a write
  (`rederiveFromSaved`, which reads the slice's sessions in a throwaway
  context: read in the writing context, the whole history stayed
  registered there, and every save after the rebuild took ~70 ms on the
  timed decade), the same write counting the slice's reviews on from
  what the slices before kept (`countReviews(on:for:)`: from scratch, a
  song placed years ago and seldom reviewed read back through every
  session in one turn), then their quiz days a slice a write, each
  phase's first slice small as the file may be cold, then the
  fingerprint, each write a function of the rows at its turn, so it
  restarts from the beginning when cut short. A slice is sized by how
  long the write before it took (`SliceSize`). The longest turn is a
  save, not a slice: on the timed decade the 9th and 31st writes' saves
  took 40–115 ms whatever they held, each right after Core Data's
  `PostSaveMaintenance: incremental_vacuum`, which, as its log shows,
  frees a fifth of the file's free pages about every 11 saves (a log
  checkpoint follows the larger ones). The free pages are what an
  open's trim of the record of changes (`trimHistory`, a week kept)
  left of a big batch of writes, the seeding's here; a person's saves
  meet the same pauses a week after a rebuild, a removal or a large
  import. Writes of a few milliseconds' folding kept those saves while
  Ana's update doubled (15 s to 28 s) and Sam's grew nearly sixfold.
  **When it moves:** by
  itself for a change to a fold, a rule it reads, or a derived model or
  column; **raise `derivedRowsRevision` by hand** for a fix outside the
  folds that changes what rows a version on main kept would hold, while
  every output stays: an adapter that copies rows into a fold's facts, a
  row's `apply` or its read back, a recompute or the rebuild. Past rows
  are rederived only when a write touches their day, so such a fix
  reaches them only through a rebuild; rows no version on main kept
  need no raise. `DerivedFactsFingerprintTests` pins it: when the pinned
  literal moves, find out why before you accept it, since every
  person's rows are rebuilt as the app next opens. A case a new rule decides joins
  `GoldenHistory`, written as the journal would keep it (the adapter
  test writes it through the journal's own writes), or in
  `foldOnlySessions` when no write keeps it, on a day or a song of its
  own: beside a stronger value that decides the same output, a change
  to its rule would leave the fingerprint where it was. Add it to
  `GoldenHistoryDecidesEachRuleTests`, which changes each case alone
  and expects the output it decides to move.
- **Tests check the derived rows after every save.** The tests'
  `Journal.inMemory(knowing:)` sets `afterSaving` (`JournalInvariants`
  SPI) to run the rules that walk a history
  (`walkingInvariantViolations()`, the folds among them) after each
  save, and records each broken one as an issue of the test.
  `uncheckedInMemory(knowing:)` is only for a long-history suite, where
  a walk at every save is quadratic, and a test that writes what the
  app never would on purpose, as a rule's own test does.
  `DaySummaryPropertyTests` writes seeded random histories through every
  write in data-model.md's derived-data table and compares the rows with
  the shipped readers; `JOURNAL_PROPERTY_SEEDS=500 just test` runs more
  seeds than the default 12, and a failing seed replays as its argument.
  A person made stale, and the golden history, are the
  `DerivedFactsTesting` SPI: tests import it, and in the app only its
  UI-test hooks (SwiftLint `derived_facts_testing_spi`).

## State machines

- **The app's journal** (`Store/JournalState.swift`,
  `Store/JournalLock.swift`): `JournalState` is open, unavailable for a
  `JournalProblem` (open elsewhere, not opened for an `OpenFailure`, or
  a save failed, for what stands in the way if anything does), or
  `noLocation`, and each event is a function returning the next state
  (`launch`, `journalClosed(because:)`, `tryAgain`, `startingNew`,
  `reopened`), the opening itself passed in, so the rule is tested
  without a store. An unavailable state knows whether Try Again failed,
  and `newJournalOffer` says from that when Start Over is offered.
  `JournalLock` is `journal.lock`, held with `flock` for the run's
  life, so a second copy is told apart (`heldElsewhere`).
  The app's `JournalHost` holds both. Tests: `JournalStateTests`,
  `JournalLockTests`.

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
  tuner, a Review window's takes, the preferences) takes each stage
  before any part takes the next. A part decides every stage
  (`take(_:toward:)` has no default), takes it synchronously, never
  posting a notification or running a modal, and is held weakly.
  Removing the person practicing hands over first
  (`remove(_:handingOverTo:choosing:by:)`): their sessions end, the
  next person is chosen, and only then does the removal begin, so no
  screen of theirs is still reading as the journal ends their reads.
  The app's `PeopleModel` holds the switcher; the app's `CLAUDE.md`, *Who's
  practicing*, says how a model takes part. `PreferencesModel`
  (`People/Settings/`) is the part that holds the person practicing's
  preferences for the whole app: it reads the one chosen's as the switch
  builds, keeps a change as its field alone, a slider's once it rests,
  and saves one still moving as the switch saves, for the person who
  moved it. Which journal it keeps in, and whose they are, is a
  `SettingsBinding` (`unbound`, `bound` for no one, `practicing`), as
  the app's pedals' is: no one, or a read that failed, shows the
  defaults, never the last person's. Tests: `PreferencesModelTests`,
  `SettingsBindingTests`. It lives here, beside the
  SwiftData models, because what it switches between is the journal's
  `Person`. Tests: `PersonSwitchTests`, `PersonSwitcherTests`.
