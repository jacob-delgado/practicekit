# Quiz (`Sources/Quiz/`)

The Daily Quiz: its question bank, the planner that chooses each day's
ten, the ratings, the scoring, and the run of a day's quiz. The
package's `CLAUDE.md` still applies; this names the state machine that
lives here, so a change to it starts from its type and its tests.

## What lives elsewhere

- **The topics, the ranks and a topic's standing** (`QuizTopic`,
  `QuizRank`, `QuizStanding`: its rating, the expected score, the bands
  and `answering(_:right:)`) are in PracticeVocabulary, so the journal
  folds a quiz day's answers with the same step the quiz takes, without
  importing Quiz. Quiz keeps the questions, the planner, the scoring,
  the standings over a history (`QuizRating`) and the words said about
  a standing (`keptRankSaid`, `RatingChange`).
- **What the planner remembers of earlier answers** (`QuizMemory`: each
  question's latest, each topic's misses and last ten) the app reads
  from what the journal keeps (`Journal.quizRecall(of:)`), never every
  answer; `QuizMemory(history:)` is the same rule over every answer,
  and the journal's tests hold the two equal (`QuizRecallTests`).
- **The days' scores and the standings at their ends** (the streak,
  perfect 10s and days ever, the rating charts, the standings before
  today and now) the app reads from what each ended quiz day keeps
  (`Journal.quizSums(of:from:)`, `quizStandings(of:endingBefore:)`;
  Progress's `quizRatings(of:from:daysASlice:between:)`, a span of
  days a slice, which counts the days in the file), and only the last
  30 days' answers, for their points and time;
  `QuizScoring.days(from:)` and `QuizRating` are the same rules over
  every answer, and the journal's tests hold them equal
  (`QuizSumsTests`).

## State machine

- **Daily Quiz run** (`Run/QuizRun.swift`): a run always has a question
  showing, each `Asked` with its `answer`: `waiting`,
  `answered(choice:right:seconds:)` or `left(seconds:)`.
  `QuizRun.start(...)` begins a run (nil when the planner has no
  question). `answer(_:at:)` refuses `.answered` or `.noSuchChoice` and
  returns the question to keep; `next(at:root:)` refuses
  `.notAnswered` and returns `.asking`, or `.over` after the tenth;
  `leave(at:)` never refuses, and returns the questions left, to keep.
  Time counts from the question's last playing (`played(at:)`). A day
  as it ended is a `QuizResult`: the questions missed are the day's ten
  less those answered, so a quiz the app quit during reads as stopped.
  The app's `QuizModel.Phase` is `ready`, `asking(run, day:)` or
  `done(result)`. Tests: `QuizRunTests`, `QuizResultTests`.
- **The streak's count** (`Rules/QuizStreakCount.swift`): the quiz's
  open reads the last 30 days, and the days before them apart, a span
  of days a turn (`Journal.quizScores(of:before:)`), as a decade of
  them read at once held the main actor past the bar. The count is
  `unread`, `reading(before:)`, `read(before:scores:)` or
  `failed(before:)`, each for the first of the 30; `read(_:before:)`
  and `failed(before:)` throw `Superseded` unless that read is the one
  under way. What shows (`shown(recent:from:today:)`) is `counting`
  until both parts are in, never a streak of 0 days, `counted` once
  they are, a day in both scored its higher (`scores(_:)`), and
  `unavailable` once the read failed, read again by the next summary.
  Tests: `QuizStreakCountTests`; the journal's `QuizSumsTests` merge
  its reads by the same rule.
