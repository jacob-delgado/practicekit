---
paths:
  - "**/*.swift"
  - "**/Package.swift"
---

# Swift: style, design and tests

Root `CLAUDE.md` holds the rules for every change; these are for Swift, in
the app, the packages and the tools. `Packages/PracticeKit/CLAUDE.md` adds
the package's own.

## Style

- **The [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/)
  are the baseline.** `swift format` (`.swift-format`) and SwiftLint
  (`.swiftlint.yml`, `--strict`) enforce the rest: **read the numbers in
  those files, never in prose.** A compiler warning fails CI; `CI=true just
  check` holds a branch to that (`.claude/rules/build-tooling.md`,
  *Warnings*).
- **Directory size** answers to a file budget
  (`scripts/check-package-size.sh`, numbers in
  `scripts/package-size-budgets.txt`). On a trip, **split** when the
  grouping has a second reason to change, or **bump** with the reason
  written above the entry and a row in `package-size-budget-history.md`.
  "The gate was in the way" is neither.
- **Doc comments on public API** are expected, as the Swift guidelines ask.
- **Errors are typed.** SwiftLint refuses `try?` and an empty `catch`
  (`no_silent_try`, `no_empty_catch`); where carrying on is right, an
  explicit `catch` says why.

## Design

- **SOLID as a lens, not ceremony.** Single responsibility per type and
  module; open to extension by a new enum case, or by a new conformance
  where the set is open. A `switch` where a new case needs a decision of
  its own lists every case, with no `default:`, so the compiler points to
  it; a `default:` arm is exhaustive too, and hides the new case. Small
  protocols declared where they are used; depend on a seam, not a concrete
  type, where a test needs to substitute it.
- **Value types first.** Prefer `struct` and `enum`; reach for a class when
  identity or shared mutable state is the point (an audio engine, an
  `@Observable` model).
- **State machines are declared.** When behavior depends on which of
  several modes something is in (playback, import, the speed trainer),
  model the modes as an `enum` with associated data; never infer the mode
  from bools or optionals. A machine that owns its state moves by
  `mutating` transitions that throw a typed refusal when the state can't
  allow them (`LaunchTunerScreen`, `MinuteDrill`, `Transport`); one derived
  from other state is built from it afresh and returns what to do, for its
  owner to carry out (`ClickHandOff`). One driven by events, with an answer
  to every event in every state, returns the next state without throwing,
  left as it is where an event doesn't concern it (`PlayedOnCount`); only a
  command its caller rules out is refused, and the caller reports it
  (`Mistake.report`), as `SongClickState` refuses a click played on while
  the song plays. ARCHITECTURE.md, *State machines*, lists them.
- **Concurrency is structured.** Swift 6 strict concurrency is on. Use
  `async`/`await` and actors; no detached tasks or GCD without a written
  reason. The audio render thread is the exception and has rules of its
  own (`Sources/AudioEngine/CLAUDE.md`).
- **Composition over inheritance.**

## Code smells

A smell is a hint to look closer, weighed against YAGNI. Lint catches the
mechanical ones; review looks for:

- a `String`/`Int`/`Double` carrying domain meaning (semitones, a playback
  rate, a stem name) → a named type or enum;
- a boolean parameter that forks behavior → two functions or an enum;
- a type set up differently in some flows (`nil` until "ready") → separate
  types, or a state enum;
- one change touching many files → centralize the knowledge;
- a view doing work (file I/O, audio, parsing) → move it to the package and
  inject it;
- `force_unwrapping` (lint-refused), `try!`, or `fatalError` for a state the
  user can reach → handle it.

## Tests

- **Black-box only.** Test through the public API. `@testable import` is
  refused by SwiftLint's `no_testable_import` rule. If something seems
  untestable that way, fix the API.
- **Swift Testing** (`import Testing`, `@Test`, `#expect`, `#require`) for
  unit tests; **XCTest** only for UI tests, which need `XCUIApplication`.
- **Arrange, Act, Assert, marked.** Every test marks its parts with
  `// Arrange`, `// Act`, `// Assert` on their own lines; `// Act & Assert`
  when the call sits inside its check; labeled steps (`// Act: open`,
  `// Assert: shown`) for a flow whose intermediate states are the
  contract, or, in a UI test, for each check along one launch
  (`App/CLAUDE.md`, *What a UI test is for*). `Tools/TestShape` enforces
  it (`just lint-testshape`, pre-commit, CI). It is a floor: ask of every
  Assert whether it would fail if the Act did nothing.
- **Parameterized tests** (`@Test(arguments:)`) when cases differ in data,
  not behavior.
- **Fixtures are synthesized, never copyrighted.** Generate the audio a
  test needs (a click track at a known tempo, a chord detuned by a known
  amount).
- **Coverage floors live in `justfile`.** They guard against regressions
  and are not targets: never contort a design to reach a number.
- **A time limit guards only a wait that might never end**, never work
  that yields to other tests, and allows for the whole target's run:
  Swift Testing starts a target's tests together, so a limit counts from
  then (`Packages/PracticeKit/CLAUDE.md`, *Tests*, has the case). A limit
  that fails in a full run: one on work comes out; one on a wait gets
  room.
- **A rule gets a unit test; a UI test checks what only the app shows**: a
  flow, a screen's state, keyboard and VoiceOver reach, the audit, a view's
  own decisions, and the app's glue into a rule (`App/CLAUDE.md`, *What a
  UI test is for*). Every new screen gets a UI test that runs Apple's
  accessibility audit (`app.auditAccessibility()`).
