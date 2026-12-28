# Reports (`Sources/Reports/`)

Practice reports and the replies to them: made from the journal, sent
as a `.practicekit` package, reviewed elsewhere, and taken back in. The
package's `CLAUDE.md` still applies; this names the state that lives
here, so a change to it starts from its type and its tests.

## The file's version

`PracticeReport.currentVersion` is 3, raised when a field changes
meaning or becomes required. `PracticeReport.read(from:)` reads a
file's version and kind before the rest and refuses another version's
file (`PracticeReport.OtherVersion`): one newer than this, of any kind,
before the rest is decoded; and one older than version 3, of either
kind, which names its songs by title alone, which two songs can share.
Since version 3 a report and its reply name each song by its
`SongID`, its name, its artist and its length (`PracticeReport.Song`,
read from the journal at once by `SongLookup`, as a shared take's is
too; the review tells two of one title apart by artist, then length,
`name(of:)`), and a reply's
goal or mark is on that song only while the library has it
(`takeIn(to:songs:at:)`). A version 3 report carries the day the
person's history began (`historyBeganOn`: the day they were added, or
its first session's day if earlier) and their time zone, which names
it. Version 3 is the first written after the fresh start, so no field
of it is missing from a file made before it was kept: each field is
required unless nil means something of its own (a step with no
tempo, a session never rated), and a file without one is refused as
damaged (`ReportFileTests`). Each refusal says what to do next
(`OtherVersion.sentence`), in File › Open Report or Reply…'s alert
and in the review window (`ReviewModel.Unreadable.otherVersion`).
`ReplyDraft.currentVersion` is 2, its marks kept by song identity.
Tests: `ReportFileTests`, `ReviewModelTests`, `TwoSongsOfOneTitleTests`.

## State machines

- **Reply as written** (`ReplyDraft`): comments by subject, goals and
  progress marks, each keeping the identity it was first written with,
  and what was taken out since the reply was first sent
  (`PracticeReport.takenBack`). A reply sent again is taken in once,
  the latest send wins, and what it took out is removed, unless the
  person already answered it; all of it comes in, in one write, or none
  does (`ReplyImport`; the journal's side is `Journal.receive(_:for:at:)`
  of an `IncomingReply`, in `Journal/Replies/`). `ReplyDrafts` keeps each report's
  reply as sent in the library, in a folder of each reviewer's own
  (`.practicekit/replies/<reviewer>/`, so one never goes on from, nor
  sends, another's comments; `ReplyPerReviewerTests`), and beside it
  the reply as written since (`<report>.written.json`), so a report
  opened again goes on from both (`goingOn(from:)`: a comment cleared
  or a goal removed since a send keeps the identity it was sent with,
  and so stays gone); a copy that couldn't be read is set aside under
  a dated name before one is kept over it, unless it reads by then as
  a newer version's, which is never moved nor kept over; one that
  can't be read, or seen, in a folder that can't be searched or a
  library that isn't there, as with its drive unplugged, is never
  taken for none (`ReplyDraftsLeftAloneTests`; `OpenedReport` unplugs
  its drive). Tests: `ReplyDraftTests`, `ReplyDraftsTests`,
  `ReplyTakeBackTests`, `ReplyTests`.
- **The review window** (`ReviewModel.State`, in `Review/`):
  `reading`, `unreadable(why)` or `reviewing(report, draft)`; the draft
  exists only beside the report it answers. `read()` runs from
  `reading` alone, so the window showing again keeps what is written.
  What closing or quitting would lose (`lostOnClosing`, `lostAtQuit`),
  which the window and Quit ask about: a reply sent but not kept, and
  the reply as written that couldn't be kept, or won't be, a change
  waiting over a newer version's copy. Quit holds a closed
  window's reply that couldn't be kept, to ask about and try again,
  until a window shows the same reply, to its report by its reviewer
  (`ReviewsAtQuit`: joined once read), as that one went on from what
  was kept and is the newer. A window keeps the reply of each reviewer
  it showed for its life (`RepliesByReviewer`), so choosing someone
  else, then them again, goes on with what couldn't be kept rather
  than reading over it. Tests:
  `ReviewModelTests`, `ReviewsAtQuitTests`; UI tests:
  `ReportReviewUITests`, `ReportsUITests`.
- **The window's copies of the reply** (`ReviewModel.SentCopy`, in
  `ReviewModel+SentCopy.swift`, and `ReviewModel.WrittenHere`, in
  `ReviewModel+WrittenHere.swift`): the model holds one of each, and
  the window and Quit read only what is worked out from them
  (`sentProblem`, `writtenProblem` and `writtenKeeping`, projections,
  not machines; said by the app's `ReplyCopyNotices`, and asked by
  `QuitSaves`). Each is driven by events, as `PlayedOnCount` is: a
  read, a change, a keep that worked or failed, a newer version's copy
  or an unreadable one found. Every event has an answer in every
  state, so none throws, and one that doesn't concern a state leaves
  it as it is; which event follows which is the model's to get right.
  The model does the file work (`ReplyDrafts`) and tells the copy how
  it went.
  - The copy sent: `notReadYet`, `kept(reply)` (read, blank when none
    was sent, or kept as sent since), `unreadable` (left as it is,
    read again by Try Again), `damaged(keptAs:)` (set aside by the
    read, Show in Finder), `newerVersion` (never kept over, Check for
    Updates…), `notKept(reply)` (Try Again keeps it as sent, not as
    written since) and `notKeptOverUnreadable(reply)` (Try Again sets
    the unreadable copy aside first). The reply as written read late
    goes on from `kept` alone (`goingOn(_:)`).
  - The copy written here, over the one written before: `notReadYet`;
    `unreadable`, with nothing written over it yet;
    `waitingOverUnreadable(keep:)` and `notKeptOverUnreadable`, whose
    keep sets it aside, dated, first; then `kept(over:)`,
    `waiting(keep:over:)` and `notKept(over:)`, each over what's said
    of the one before (`WrittenHere.Before`: `nothingToSay`;
    `damaged(keptAs:)`, said until the window closes or a keep finds
    the copy written here unreadable; or
    `newerVersion`, never kept over while it's there, so what is
    written can't be kept, until a keep finds it gone). A change waits
    half a second (its keep, a task, lives in the waiting states, and
    each event that ends a wait hands it back to be cancelled), and is
    kept at once as the window closes or the app quits
    (`keepWhatWaits()`). Try Again keeps the reply gone on from the
    sent copy it read unless `keepsAChangeUnasked` says no, and keeps
    the reply as written once a press.
  - A read never replaces what is written: each copy says whether a
    read concerns it (`awaitsRead`: only `notReadYet` and
    `unreadable`) and whether it took one; the model reads the disk
    only when one is awaited, and goes on from a reply only when it
    was taken.
  - A copy set aside before a keep is read first: one that reads by
    then as a newer version's is left where it is, and said
    (`foundANewerVersion()`, on each copy), whether the set-aside
    comes at a send, a keep, Try Again or Quit's retry. A keep that
    finds the one before unreadable, though the window read it, keeps
    nothing over it (`foundUnreadable`, on each copy), and the next
    keep sets it aside first (the sent copy's at Try Again, the one
    written here's at the next change or Try Again), so it never waits
    on the copy reading again; one the window read as a newer
    version's still is, and is never moved, until a keep gets past its
    read and so finds it gone.
  - A new mode is a case on the copy it belongs to, and a new kind of
    one before a case on `Before`: the compiler then names every
    `switch` that must place it, the tests' own included, so
    `everyKindHasAState` then wants a state of it. Each copy's tests
    list every state in `states`, with every `Before` under each
    `over:` case, and take each as a row in every table named in
    `tables`, in that order; `eachTableHasARowForEveryStateInTurn` names
    a table missing one. A new table goes in `tables` by hand: Swift
    can't list a type's static properties.
    Tests: `SentCopyTests`, `WrittenHereTests` (each event and query,
    state by state), `ReviewTryAgainTests`, `ReviewKeepsWrittenTests`,
    `ReviewWrittenProblemTests`, `ReviewModelTests`,
    `ReviewsAtQuitTests` (the model's file work, each opening the
    `OpenedReport` fixture), `SentProblemTests` (what is said); UI
    tests: `ReportReviewUITests`, `ReplyDraftUITests`.
- **A shared session's ending** (`PracticeReport.Session.ending`): the
  journal's `PracticeSession.Ending`, read leniently, so an ending a
  newer version names reads as not known rather than failing the
  report. Tests: `ReportEndingTests`.
- **The share sheet's days** (`DaysToShare`, read from the journal with
  the takes recorded in them, in `DaysRead`): `reading`,
  `read(days, takeCount:)` or `unreadable`, when nothing is shared until
  the person can choose which notes to keep private; `DaysRead.read`
  makes `read` or `unreadable` from a read, afresh for each choice of
  days and each Try Again. Share and Save stay on while the days are
  being read, then need a session, or a take the person lets go
  along. The takes counted are the ones sent: the person's own takes
  of the library's songs, as each take is kept for the person who
  recorded it. Reports never sees a take: the app's
  `ReportDraft.takes(of:recordedBy:in:)` reads the person's alone,
  through `TakeFiles`, and hands `DaysRead.read` its count, so a new
  caller must do the same. A Share or Save's failure is said of that
  attempt alone.
  Tests: `DaysToShareTests`.
