# Reports (`Sources/Reports/`)

Practice reports and the replies to them: made from the journal, sent
as a `.practicekit` package, reviewed elsewhere, and taken back in. The
package's `CLAUDE.md` still applies; this names the state that lives
here, so a change to it starts from its type and its tests.

## State machines

- **Reply as written** (`ReplyDraft`): comments by subject, goals and
  progress marks, each keeping the identity it was first written with,
  and what was taken out since the reply was first sent
  (`PracticeReport.takenBack`). A reply sent again is taken in once,
  the latest send wins, and what it took out is removed, unless the
  person already answered it (`ReplyImport`; the journal's side is
  `Journal.receive` and `Journal.takeBack`, in
  `Journal/Skills/ReportReplies.swift`). `ReplyDrafts` keeps each report's
  reply as sent in the library (`.practicekit/replies/`), and beside it
  the reply as written since (`<report>.written.json`), so a report
  opened again goes on from both (`goingOn(from:)`: a comment cleared
  or a goal removed since a send keeps the identity it was sent with,
  and so stays gone); a copy that couldn't be read is set aside under
  a dated name before one is kept over it; a backup carries them
  (`LibraryBackup.replies`), or a restored library would send each item
  again under a new identity. Tests: `ReplyDraftTests`, `ReplyDraftsTests`,
  `ReplyTakeBackTests`, `ReplyTests`.
- **The review window** (`ReviewModel`, in `Review/`):
  `reading`, `unreadable(why)` or `reviewing(report, draft)`; the draft
  exists only beside the report it answers. `read()` runs from
  `reading` alone, so the window showing again keeps what is written.
  A kept reply read late is gone on from (`ReplyDraft.goingOn(from:)`),
  never put in place of what was written, and a reply sent but not kept
  is kept as sent (`DraftProblem.notKept(sent)`). A kept reply this
  version can't read is set aside before the next send could replace
  it when it is damaged (`ReplyDrafts.Failure.damaged`, carried by a
  backup as it is), and left as it is, never kept over, when a newer
  version kept it (`.newerVersion`); either is said without Try Again
  (`DraftProblem.damaged(keptAs:)`, with Show in Finder, and
  `.newerVersion`, with Check for Updates…). The reply as written is
  kept half a second after each change (`WrittenCopy`: `kept`,
  `waiting` or `notKept`), and at once as the window closes or the app
  quits (`keepWhatWaits()`). One written before that can't be gone on
  from is said as the sent one is (`WrittenProblem`): `notRead` is left
  as it is, read again by Try Again while nothing is written here, and
  set aside, dated, before what is written here is kept over it;
  `damaged(keptAs:)` was set aside by the read; `newerVersion` is left
  as it is and never kept over. What closing or quitting would lose
  (`lostOnClosing`, `lostAtQuit`), which the window and Quit ask
  about: a reply sent but not kept, and the reply as written that
  couldn't be kept. Quit holds a closed window's reply that couldn't be
  kept, to ask about and try again, until a window shows its report
  (`ReviewsAtQuit`: joined once read), as that one went on from what
  was kept and is the newer. Tests: `ReviewModelTests`,
  `ReviewKeepsWrittenTests`, `DraftProblemTests`,
  `ReviewWrittenProblemTests`, `ReviewsAtQuitTests`; UI tests:
  `ReportReviewUITests`, `ReportsUITests`.
- **A shared session's ending** (`PracticeReport.Session.ending`): the
  journal's `PracticeSession.Ending`, read leniently, so an ending a
  newer version names reads as not known rather than failing the
  report. Tests: `ReportEndingTests`.
- **The share sheet's days** (`DaysToShare`, read from the journal with
  the takes recorded in them, in `DaysRead`): `reading`,
  `read(days, takeCount:)` or `unreadable`, when nothing is shared until
  the person can choose which notes to keep private; `DaysRead.read`
  makes `read` or `unreadable` from a read. Share and Save stay on
  while the days are being read, then need a session, or a take the
  person lets go along. The takes counted are the ones sent: every
  take of the library's songs, whoever played it, until a take keeps
  its person (#406). A Share or Save's failure is said of that attempt
  alone. Tests: `DaysToShareTests`.
