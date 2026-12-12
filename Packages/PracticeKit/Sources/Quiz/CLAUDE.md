# Quiz (`Sources/Quiz/`)

The Daily Quiz: its question bank, the planner that chooses each day's
ten, the ratings, the scoring, and the run of a day's quiz. The
package's `CLAUDE.md` still applies; this names the state machine that
lives here, so a change to it starts from its type and its tests.

## State machine

- **Daily Quiz run** (`Run/QuizRun.swift`): a run always has a question
  showing. `answer(_:at:)`, `next(at:root:)` and `leave(at:)` are its
  transitions; each refuses what the question showing has no use for
  (`QuizRun.Refusal`) and returns what the app keeps in the journal.
  Time counts from the question's last playing (`played(at:)`). A day
  as it ended is a `QuizResult`: the questions missed are the day's ten
  less those answered, so a quiz the app quit during reads as stopped.
  The app's `QuizModel.Phase` is `ready`, `asking(run, day:)` or
  `done(result)`. Tests: `QuizRunTests`, `QuizResultTests`.
