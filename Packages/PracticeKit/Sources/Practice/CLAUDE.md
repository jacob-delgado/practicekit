# Practice (`Sources/Practice/`)

The practice method's rules: sessions and their steps, the rep coach,
the drills, and the flash cards. The package's `CLAUDE.md` still
applies; this names the flash cards' state machines, so a change to
one starts from its type and its tests, not from the app's model.
ARCHITECTURE.md, *State machines*, maps the rest of this module's (the
session run, the plan, the rep coach, the drills, the review step's
run through) with every other machine in the app. The cards themselves
are Theory's (`Cards`, `TheoryPage`, `ModeHearing`); how they are dealt
and boxed is here (`CardDeck`, `CardDeal`, `Leitner`).

## State machines

Each is a value type whose transitions return the next state or refuse:
`CardDeal` throws a typed refusal, and `Leitner.Standings` returns nil.
The app's model holds it and does the side effects around a transition,
in the order it needs: an answer is saved and the cards read again
before `answered(...)`, which deals the next card from them. Its views
switch over it.

- **Flash card deal** (`Cards/CardDeal.swift`): the deck dealt, its
  day and the standings it was dealt with, the position, the Which
  Mode hearing, and a face of `unread`, `empty`, `question(card)` or
  `answer(card)`. `turned()` and `answered(...)` refuse a face they
  don't apply to; the card held is the one asked, so an answer is
  always to it. Each deck's order is `CardDeck.cards(...)`. The app's
  `LearnModel` holds one `deal`. Tests: `CardDealTests`,
  `UnreadCardsTests`.
- **Card standings** (`Leitner.Standings`): `unread` or `read`; no
  answer moves a card while unread, and a deal on unread standings
  asks nothing. Tests: `LeitnerTests`.
