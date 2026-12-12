# Practice (`Sources/Practice/`)

The practice method's rules: sessions and their steps, the rep coach,
the drills, and the flash cards. The package's `CLAUDE.md` still
applies; this names the state machines that live here, so a change to
one starts from its type and its tests, not from the app's model.

## State machines

Each is a value type whose transitions return the next state or throw
a typed refusal; the app's model holds it, does the side effects (the
journal, sound) after a transition, and its views switch over it.
ARCHITECTURE.md, *State machines*, maps every machine in the app.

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
