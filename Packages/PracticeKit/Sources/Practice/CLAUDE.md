# Practice (`Sources/Practice/`)

The practice method's rules: sessions and their steps, the rep coach,
the drills, and the flash cards. Practice imports only Theory: a coach
rule that reads the journal's types (`GuitarPart`, a cold run kept)
goes in Coaching, which imports Journal, Practice and Theory
(ARCHITECTURE.md). The package's `CLAUDE.md` still
applies; this names the flash cards' state machines, and Today's and
the session's that the app's models hold, so a change to one starts
from its type and its tests, not from the app's model.
ARCHITECTURE.md, *State machines*, maps the rest of this module's (the
session run, the plan, the rep coach, the drills, the review step's
run through) with every other machine in the app. The cards themselves
are Theory's (`Cards`, `TheoryPage`, `ModeHearing`); how they are dealt
and boxed is here (`CardDeck`, `CardDeal`, `Leitner`).

## State machines

Each is a value type. The cards' transitions return the next state or
refuse: `CardDeal` throws a typed refusal, and `Leitner.Standings`
returns nil. The app's `LearnModel` holds them and does the side
effects around a transition, in the order it needs: an answer is saved
and the cards read again before `answered(...)`, which deals the next
card from them. Its views switch over them.

Today's are the session's to come. The day plan and the plan shown are
driven by events and never refuse (`DayPlan`, `TodayPlan`): each event
takes the plan as it stands and returns the next, so the plan shown
keeps the person's edits through a refresh. Whether the song is stuck
is derived instead, built afresh from what it reads (`SongMomentum`).
The app's `TodayModel` holds each, and keeps or forgets the person's
second sitting as the day plan says. Today's sheet, one at a time, is
the app's alone (`TodaySheet`, ARCHITECTURE.md).

The session's are driven by events, with an answer to each in every
state, so they never refuse: `StepPlaying`, `SongsPlayable`,
`StepSetUps` and `TestSetUps`. The app's `SessionModel` holds each,
tells it each event, and carries out what follows a change. The coach panel's stage is
derived instead, built afresh from the session run each time it is
read (`CoachStage`); and the run through's question gate is a value the
model holds and replaces (`QuestionGate`).

- **Flash card deal** (`Cards/CardDeal.swift`): the deck dealt, its
  day and the standings it was dealt with, the position, the Which
  Mode hearing, a face of `unread`, `empty`, `question(card)`,
  `answer(card)` or `allAsked(count:)`, and the card's `place` ("3 of
  12"). `turned()` and `answered(...)` refuse a face they don't apply
  to; the card held is the one asked, so an answer is always to it. A
  deck asks each card once and ends at `allAsked`; Due, whose answered
  cards leave it, ends `empty`. `cardsRead(...)` reads the person's
  cards again as the page comes back: the card asked keeps its face
  while it is still in the deck, and a deal of an earlier day is dealt
  again. Each deck's order is `CardDeck.cards(...)`. The app's
  `LearnModel` holds one `deal`. Tests: `CardDealTests`,
  `CardsReadAgainTests`, `UnreadCardsTests`.
- **Card standings** (`Leitner.Standings`): `unread` or `read`; no
  answer moves a card while unread, and a deal on unread standings
  asks nothing. Tests: `LeitnerTests`.
- **The day plan** (`Plan/DayPlan.swift`): the planned length and the
  sitting it is for, `first`, `whole` (a long day as one) or
  `second(ofDay:)`. Another length chosen on the second sitting goes
  back to the first and forgets the second; a session started moves to
  the second sitting, or after it plans the day afresh; a false start
  goes back to the first sitting and forgets the second it moved to.
  `choose`, `sessionStarted` and `falseStart` return `DayPlan.Kept?`
  (`keep(dayMinutes:)`, `forget`, or nil for nothing to do) for the app
  to keep or forget the second sitting for the person's return;
  `plan(as:)` and `restore(secondOfDay:)` return nothing. The app's `TodayModel`
  holds one `day`. Tests: `DayPlanTests`.
- **Today's plan** (`Plan/TodayPlan.swift`): `waiting(chooseFirst |
  tooShort(minimum:))` or `shown(draft, for:, fit:)`, the draft as the
  person edits it. `replanned(for:fit:isEditing:)` returns the same
  plan for the same choices, so a refresh keeps the person's edits; the
  hour after tuning or a review's song length read late refits only a
  plan as suggested, once Edit Plan closes. The app's `TodayModel`
  holds one `plan`. Tests: `TodayPlanTests`.
- **Song momentum** (`Progress/SongMomentum.swift`): `unread`,
  `moving` or `stuck(StuckTempo?)`, built from the song's tempo verdict
  (the stuck tempo and section) or, with no verdict, its passes by day.
  Coaching's `SongMomentum(recent:rules:)` works out those days from the
  song's recent sessions, each on the day it counts for; the app's `TodayModel` holds one
  `momentum`. Tests: `SongMomentumTests`, and Coaching's
  `RecentMomentumTests`.
- **The step's song as played** (`Session/Played/StepPlaying.swift`):
  what shows the session step's song (`nothing`, `player`, `click`)
  and what the last player to close on the step showed and played. A
  run marked on any screen is credited from it (`runMarked`), to the
  click too: the player showing, else the click, else the closed
  player, with what every player of the step played since the last run
  (`PlayedSinceLastRun.followed(by:)`); the coach reads `playing`, by
  the same order; a run covers the stretch of the last pass played
  through, else the one played longest. Generic over how a song plays
  because Coaching's `HowPlayed` holds Journal types (`GuitarPart`),
  which Practice doesn't import, and Coaching imports Practice. The app's `SessionModel` holds one
  `stepPlaying`, moved only by `changePlaying`. Tests:
  `StepPlayingTests`, `PlayedSinceLastRunTests`.
- **The step's song playable** (`Session/SongsPlayable.swift`): the
  library's songs with their tracks, those a player couldn't open, and
  those played with the click, answered for a step as `noSong`,
  `playable`, `couldNotOpen`, `withClick(click)` or `gone`, afresh each
  time. The app's `SessionModel` holds one `songsPlayable`, private to
  it, kept current as the window tells it the library changed
  (`libraryChanged`). Tests: `SongsPlayableTests`.
- **Step set-ups** (`Session/StepSetUps.swift`): which set-ups each
  step has had once as a player first showed its song (the song set to
  its left-off tempo, the cold run set up), kept for the session. It
  holds that each was done, never the tempo, which the app works out
  (`SessionModel.leftOffBPM`). Tests: `StepSetUpsTests`.
- **A step's set-up for its test** (`Session/TestSetUps.swift`): what
  each step's set-up for the run that tests its song still holds
  (`TestSetUp`: Key at the band's key, the song's guitar off, the band
  heard) and Key's move (`KeyMove`), for the run only. A player shows
  it, and follows the person's changes (`follow`), which end their part
  of it; leaving the step drops it from the player and keeps it for
  coming back (`left`), and the run marked drops it for good
  (`runPlayed`), each giving Key's move back to say. Never saved. The
  app's `SessionModel` holds one `testSetUps`, and `PlayerModel` plays
  what it is handed (`hold`, `dropTheTestSetUp`). Tests:
  `TestSetUpsTests`, `KeyMoveWordsTests`.
- **The window's sidebar in a session** (`Session/SidebarHold.swift`):
  `persons`, or `putAway(restoring:)` the person's columns, driven by
  the room the session needs changing (`SessionRoom`: Focus and the
  mixer kept open, each counted only on the session's screen) and by
  the window's columns changing; it never refuses. Generic over the
  columns (`SidebarColumns`), SwiftUI's in the app, which Practice
  doesn't import. Held by the window, not the session: the app's
  `SidebarGivesWay` keeps one. Tests: `SidebarHoldTests`.
- **The coach panel's stage** (`Session/Coach/CoachStage.swift`): where
  the step's coach is, derived from the session run (its step's run
  through and rep coach) and what the step's scale awaits
  (`ScaleAwaits`: its run from memory, free play after it, or runs in a
  row): `scaleFromMemory`, `freePlay` (a review's minute or a recall's
  phrases, no runs to mark), `runThrough(...)` waiting on the run or an
  answer, `firstRun(cold | warm)`, `counting`, `loopingTheSlip` (after
  the run through, or after a missed run once more), `awaitingOnceMore`
  and `done` (the cold run alone, or a review clean through or once
  more), so a reader switches over the stage alone. It says what Return and Delete do there
  (`MarkKeys`: mark a run, answer Kept Going or Stopped, skip saying
  where, or nothing left), whether help is offered, what counts as
  clean above the marks (`cleanMeans(of:)`), and what VoiceOver hears
  as a run is marked (`markSaid`, asked of the stage the run was marked
  in, before the mark moves it on, with the count the mark made,
  `RepCoach.count(after:)`). The app's
  `SessionModel.coachStage` builds it; `CoachView` switches over it,
  `CoachMarkRow` says its clean, and `record`, `canMark` and
  `markTitle` read its keys. A run marked while what it's played to
  counts in is refused by the session run (`SessionRun.CountIn`, which
  every `record` is passed), the app reading it in
  `SessionModel.stepCountIn` from `StepPlayer` and `StepClick`. Tests:
  `CoachStageTests`, `MarkSaidTests`, `MarkedInACountInTests`.
- **The question gate** (`Session/Coach/QuestionGate.swift`):
  `noQuestion`, `opening(askedAt:)` or `open`. A run through's question
  takes answers only once it has shown for `QuestionGate.delay`, so a
  Return pressed for the run doesn't answer the question it brings up.
  The app's `SessionModel.questionGate` is set as a question is asked
  and opened by the player bar's task after the delay. Tests:
  `QuestionGateTests`.
