# CLAUDE.md

Guidance for Claude Code in this repository: the rules every session needs,
and pointers to the rest. An area with rules of its own keeps them in a
`CLAUDE.md` beside its code, or in `.claude/rules/` when the rule spans
directories; the index at the end lists both. Read an area's guide before your
first edit there.

## What this project is

PracticeKit is a native macOS app (SwiftUI, Swift 6, latest macOS only) for a
novice guitarist to practice along with recorded songs. It separates a song
into drums, bass, other (where the guitar lives) and vocals, then plays the
four stems live with per-instrument faders, mute and solo, A-B loops, a speed
trainer, slow-down and transpose without changing pitch or tempo, and
automatic correction of recordings that are slightly off A440. It also
exports fixed practice mixes for other players. The library's layout is the
app's own (ARCHITECTURE.md, *The library on disk*).

It ships as one ad-hoc-signed DMG on GitHub Releases with Sparkle updates: a
user never needs Homebrew, Python or the Terminal. Separation runs Demucs
`htdemucs_ft` natively on Core AI (GPU); time-stretching is Signalsmith
Stretch; MP3 export links LAME. The evidence behind each choice is in
`spikes/*/REPORT.md`, and ARCHITECTURE.md is the map.

The GitHub repository is `jacob-delgado/practicekit`.

## Common commands

The toolchain is pinned in `mise.toml` (Xcode in `.xcode-version`). After
cloning: `mise trust && mise install && just setup`.

| Command | Does |
| --- | --- |
| `just` | every recipe, with descriptions |
| `just run` | build and open the app |
| `just xcode` | open the project in Xcode |
| `just test` | unit tests (the packages and TestShape) and the gate scripts' tests |
| `just test-cover` | the packages' unit tests with the coverage floors |
| `just test-ui` | UI tests and Apple's accessibility audit |
| `just test-ui-only LearnUITests` | the named UI test suites only |
| `just lint` | every `lint-*` recipe |
| `just fmt` | format everything in place |
| `just check` | **the full gate** CI runs (UI tests separately) |

## Working agreement

Prescriptive defaults. Override only when the user explicitly asks.

- **Established best practice outranks a convention written here.** These
  rules were carried over from the maintainer's Go and web repositories and
  adapted. Where Swift, SwiftUI or Apple platform practice differs, follow the
  platform and rewrite the rule in the same change. A rule stays strict only
  when its reason holds here; say the reason next to it.
- **Outline first.** For a task that would touch more than ~3 files or
  restructure a module, outline the approach and wait for confirmation. Small
  changes and Boy Scout improvements need no ceremony.
- **Never commit to `main`.** Every change lands through a branch named for
  its main commit type (`feat/<slug>`, `fix/<slug>`, `docs/<slug>`) and a pull
  request with a green `ci-gate`. Rebase on `origin/main`; never merge it in.
  `main` merges by rebase, so every commit lands as written.
- **Commit in logical chunks.** One logical change per commit; a pull request
  usually holds several. Conventional Commits, subject ≤ 72 characters, body
  wrapped at 72 saying why (CONTRIBUTING.md, *Commit messages*). A Boy Scout
  improvement is its own `refactor:`/`style:`/`chore:` commit.
- **Do not bypass a hook to land work.** `LEFTHOOK=0` exists for genuine
  emergencies; a failing hook is the hook working. Fix the cause.
- **No backwards compatibility before 1.0.** No shims or deprecated paths.
  A breaking change is `type(scope)!:` with a `BREAKING CHANGE:` footer.
- **Stored data decides what comes before 1.0.** A new feature that
  changes stored data (the journal, a song's files, a report or its
  reply, `.practicekit`: `docs/design.md`, *Report file*) goes in a
  release before 1.0, on the roadmap (#614), because after 1.0
  the journal only grows (`docs/data-model.md`, *How the shape changes*).
  Any other feature goes after 1.0 unless the maintainer says otherwise.
  One feature per release; a release is numbered when it's next.
- **A minor release's follow-ups ship in its patch.** A follow-up issue
  or a nit written while a 0.x.0 release is built goes in 0.x.1's
  milestone (nits on its tracker issue), and 0.x.1 is released only once
  every one is fixed. One written during a patch is fixed before that
  patch ships. A follow-up that changes stored data is a breaking change,
  so it waits for the next minor release. Why: findings parked for
  "later" piled up (one review issue grew past 90 items); a patch after
  each minor release keeps them few and finished.
- **What only a person can check is checked before the patch ships.**
  Each check a person must make by hand (a keyboard setting, a sound on
  earbuds) goes on the release's tracker as it's found, and the
  maintainer makes them with Claude on the release build before the
  patch's release PR merges. Why: a hand check after publishing finds a
  problem only once people have it.
- **Releases are the maintainer's to publish. Claude prepares, never ships.**
  Claude may write commits that feed a release, but must not, without an
  instruction naming that exact action in the moment, merge a release PR,
  push a `v*` tag or run a release workflow. Claude never creates, reads,
  prints or sets a signing key (the Sparkle EdDSA key, a Developer ID
  certificate) and never approves a release environment.
- **Scratch files** go in `tmp/` (gitignored) or the session scratchpad,
  never elsewhere outside the repo. Copyrighted audio (songs, renders, stems)
  lives only there and is never committed.

## Code style

- **Swift**: the [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/)
  are the baseline; `Packages/PracticeKit/CLAUDE.md` states only what this
  repository adds. `swift format` formats (`.swift-format`); SwiftLint
  (`.swiftlint.yml`, `--strict`) enforces the rest. **Read the numbers in
  those files, never in prose.** A compiler warning fails CI, though
  never a build here: `CI=true just check` holds a branch to that
  (`.claude/rules/build-tooling.md`, *Warnings*).
- **Shell** follows `scripts/CLAUDE.md`.
- **Language: American English** everywhere (identifiers, comments, docs,
  commit messages, UI copy). `typos` (`locale = "en-us"`) enforces it.
- **Naming**: identifiers reveal intent without a comment; a name that needs
  one is wrong. No single-letter names outside short loops.
- **Functions do one thing**: if describing one needs "and", extract.
  Complexity is capped by SwiftLint.
- **File length**: 500-line soft target, 800 hard ceiling, 700 for a test
  (`scripts/check-file-length.sh`). Past 500, a file usually holds more than
  one concern.
- **Directory size**: every grouping answers to a file budget
  (`scripts/check-package-size.sh`, numbers in
  `scripts/package-size-budgets.txt`). On a trip, **split** when the grouping
  has a second reason to change, or **bump** with the reason written above the
  entry and a row in `package-size-budget-history.md`. "The gate was in the
  way" is neither.
- **Comments**: none by default; only a non-obvious WHY. Doc comments on
  public API are expected (the Swift guidelines ask for them).
- **Errors**: never swallow one. Throw typed errors; surface them where they
  can be handled, and in the UI as a plain sentence with a recovery action,
  never raw error text. SwiftLint refuses `try?` and an empty `catch`
  (`no_silent_try`, `no_empty_catch`), Swift's errcheck. Where carrying on
  is right, an explicit `catch` says why.

## Design principles

- **SOLID as a lens, not ceremony.** Single responsibility per type and
  module; open to extension by a new enum case, or by a new conformance
  where the set is open. A `switch` where a new case needs a decision of
  its own lists every case, with no `default:`, so the compiler points
  to it; a `default:` arm is exhaustive too, and hides the new case.
  Small protocols declared where they are used; depend on a seam, not a
  concrete type, where a test needs to substitute it.
- **Value types first.** Prefer `struct` and `enum`; reach for a class when
  identity or shared mutable state is the point (an audio engine, an
  `@Observable` model).
- **State machines are declared.** When behavior depends on which of several
  modes something is in (playback, import, the speed trainer), model the modes
  as an `enum` with associated data. A machine that owns its state moves
  by `mutating` transitions that throw a typed refusal when the state
  can't allow them (`LaunchTunerScreen`, `MinuteDrill`, `Transport`); one
  derived from other state is built from it afresh and returns what to
  do, for its owner to carry out (`ClickHandOff`). One driven by events,
  with an answer to every event in every state, returns the next state
  without throwing, left as it is where an event doesn't concern it
  (`PlayedOnCount`); only a command its caller rules out is refused,
  and the caller reports it (`Mistake.report`), as `SongClickState`
  refuses a click played on while the song plays. Don't infer the mode
  from bools or optionals.
- **Concurrency is structured.** Swift 6 strict concurrency is on. Use
  `async`/`await` and actors; no detached tasks or GCD without a written
  reason. The audio render thread is the exception and has rules of its own.
- **Composition over inheritance. DRY with the rule of three. YAGNI, hard
  line**: no speculative protocols, no "just in case" code, no backwards-compat
  shims.
- **Boy Scout Rule**: every file you touch leaves better (a clearer name, a
  smaller function, a deleted dead line), as its own commit.

### Code smells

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

## Testing

**TDD for features and fixes.** Red first: a failing test that reproduces the
bug or states the behavior, watched failing for the right reason; then the
smallest change that passes; then refactor if it earns it. For a bug fix the
reproducing test is the most valuable part of the commit. Exempt: typos,
docs, formatter passes, dependency bumps, config-only changes, scaffolding.

- **Black-box only.** Test through the public API. `@testable import` is
  refused by SwiftLint's `no_testable_import` rule. If something seems
  untestable that way, fix the API.
- **Swift Testing** (`import Testing`, `@Test`, `#expect`, `#require`) for
  unit tests; **XCTest** only for UI tests, which need `XCUIApplication`.
- **Arrange, Act, Assert, marked.** Every test marks its parts with
  `// Arrange`, `// Act`, `// Assert` on their own lines; `// Act & Assert`
  when the call sits inside its check; labeled steps (`// Act: open`,
  `// Assert: shown`) for a flow whose intermediate states are the contract,
  or, in a UI test, for each check along one launch (`App/CLAUDE.md`, *What
  a UI test is for*).
  `Tools/TestShape` enforces it (`just lint-testshape`, pre-commit, CI). It is
  a floor: ask of every Assert whether it would fail if the Act did nothing.
- **Parameterized tests** (`@Test(arguments:)`) when cases differ in data,
  not behavior.
- **Fixtures are synthesized, never copyrighted.** Generate the audio a test
  needs (a click track at a known tempo, a chord detuned by a known amount).
- **Coverage floors live in `justfile`.** They guard against regressions
  and are not targets: never contort a design to reach a number.
- **Accessibility is a gate.** UI tests run Apple's accessibility audit
  (`app.auditAccessibility()`); a new screen gets a UI test that audits it.
- **A rule gets a unit test; a UI test checks what only the app shows**: a
  flow, a screen's state, keyboard and VoiceOver reach, the audit, a view's
  own decisions, and the app's glue into a rule (`App/CLAUDE.md`, *What a UI
  test is for*).

**Before declaring any task done**, run `just check`, and for anything a user
can see, the UI suites of the screens it touches (`just test-ui-only
LearnUITests PlanUITests`). The whole UI suite takes over an hour and a
half on one Mac and holds its screen throughout, so CI runs it, in parts,
nightly on `main`, and on a pull request labeled `ui-tests`
(`.claude/rules/ci-cd.md`). A pull request's UI check is those suites of
the screens it touches, run here before it is pushed; run `just test-ui`
locally only to chase what CI found. Never present work as complete
while the build is red; say what's broken and why.

- **Label a pull request `ui-tests` as you open it** (`gh pr create
  --label ui-tests`) when its screens may differ on CI's macOS 27.0.x:
  the journal's rollbacks, or a layout near CI's 1024-point window. A
  label added later starts a new run: merge on its `ci-gate`, not the
  green one before it.
- **A red nightly run is fixed before anything else merges.** Before
  merging, check the last one: `gh run list --workflow ci.yml --event
  schedule --branch main --limit 1`. If it's red, find its root cause.
  Once the fix for that cause is on `main`, other work merges without
  waiting for the next nightly. Say which commit fixed it. A failure
  whose cause isn't found holds every merge.

## Working through Xcode

When Xcode's MCP server is connected, build, read diagnostics and render
previews through it (skill `xcode-mcp`); `just` stays the gate. The project
file is Xcode's: change it with Xcode's tools. A view change is looked at in
a rendered preview, not assumed. The `UI` test plan never runs through
Xcode's test tools. Unattended, builds, unit tests and previews run with the
screen locked, UI tests don't; a tool that hangs or refuses as a session
starts means Xcode is waiting for the person to approve the agent: say so.

## UX: Apple's Human Interface Guidelines are binding

The app must feel like a Mac app and be simple for someone who has never
used audio software. Follow the
[Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/)
first; `App/CLAUDE.md` turns them into this app's rules. Start from:
[Designing for macOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos),
[Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility),
[Keyboards](https://developer.apple.com/design/human-interface-guidelines/keyboards),
[The menu bar](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar),
[Toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars),
[Sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars),
[Sliders](https://developer.apple.com/design/human-interface-guidelines/sliders),
[SF Symbols](https://developer.apple.com/design/human-interface-guidelines/sf-symbols),
[Dark Mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode),
[Onboarding](https://developer.apple.com/design/human-interface-guidelines/onboarding).

Simple-UX principles that hold everywhere:

- **Zero setup.** Sensible defaults (the library is `~/Music/PracticeKit`);
  the first import asks once before downloading the model, then shows
  progress. Nothing ever needs a terminal.
- **Plain words.** "Slower", "Key", "No guitar", not "time ratio" or
  "semitones" in primary UI. Technical settings live under Settings →
  Advanced.
- **Errors say what to do next**, in a sentence, with a button that does it.

## Dependencies and secrets

- **New dependencies require approval.** Propose it (name, license, why, and
  what it costs: binary size, transitive packages), and get explicit approval
  before adding it. Prefer Apple frameworks and the standard library.
- **License compatibility.** The app is MIT. GPL code may not be linked into
  it; LGPL only as a separate dynamic library (LAME). `dependency-review.yml`
  enforces the deny list on pull requests. Every bundled component and
  downloaded model goes in NOTICE in the same change, with its license
  as an SPDX expression, its supplier and its source: `just lint-notice`
  refuses a pinned package or vendored folder NOTICE doesn't list, and
  a license outside its allowed list (MIT, BSD, zlib, Apache 2.0; the
  LGPL for a library of its own), which grows only by approval; a unit
  test, `ModelNoticeTests`, refuses a model it doesn't list.
- **Week-long age gate.** Never adopt a version published less than 7 days
  ago (mise enforces it for tools; check a Swift package's tag date by hand).
  A known-CVE fix overrides the cooldown; name the advisory in the commit.
  Spikes are exempt.
- **Tool versions are exact pins** in `mise.toml` and `.xcode-version`; a copy
  elsewhere is gated (`scripts/check-xcode-version.sh`), never trusted.
- **Never log or print a secret.** gitleaks runs on commit and in CI.
- **The repository is public: no personal details in it.** No path into
  a home folder (the tests' made-up homes are `/Users/me`, `/Users/sam`
  and `/Users/someone`), no development team, no organization name, and
  no "Created by" header from Xcode's file templates;
  `scripts/check-privacy.sh` refuses them on commit and in CI. Logs,
  result bundles and coverage reports hold this Mac's paths and
  screenshots, so they stay in `tmp/`.

## Where the rest lives (index)

| File | Read it before you change |
| --- | --- |
| `App/CLAUDE.md` | anything under `App/`: scenes, views, UI tests, HIG specifics |
| `Packages/PracticeKit/CLAUDE.md` | Swift in the package: module rules, Swift-specific style, tests |
| `Packages/PracticeKit/Sources/Audio/CLAUDE.md` | a sound file playing, or sounds played in turn |
| `Packages/PracticeKit/Sources/Journal/CLAUDE.md` | a journal model (one schema, `just journal-shape`), how the journal opens (its folder, `journal.version`, the read-only open), a journal write or read (one context, `write { }`, closing on a failed save), Progress's tempo chart, or the switch of who's practicing |
| `Packages/PracticeKit/Sources/Pipeline/CLAUDE.md` | import or export: writing into the library, the import queue, its run and the separation model, the export sheet and its run |
| `Packages/PracticeKit/Sources/AudioEngine/CLAUDE.md` | playback, the click (its hand-off in `Sources/Metronome` too), takes, the rig, what plays along, the tuner's input and tone, or wiring any engine: what the audio threads may do, how state reaches them, the playback machines |
| `Packages/PracticeKit/Sources/PracticeVocabulary/CLAUDE.md` | a value the journal stores and every module shares: a step's kind, what a step works on, the stems |
| `Packages/PracticeKit/Sources/Practice/CLAUDE.md` | the flash cards' state machines (the deal, the standings), and Today's and the session's the app holds |
| `Packages/PracticeKit/Sources/Quiz/CLAUDE.md` | the Daily Quiz's run and results |
| `Packages/PracticeKit/Sources/Reports/CLAUDE.md` | a report, its reply as written, the review window's state and its copies of the reply |
| `Packages/LAME/ThirdParty/README.md` | LAME: its pinned sources, how to update them, and why it is a package of its own |
| `Packages/LAME/CLAUDE.md` | anything in `Packages/LAME`: `ThirdParty/` (never edited), `CLAME`'s exclude list, PracticeKit's change to LAME (`AccelerateFFT/fft_accelerate.c`), how a change is dated and published, LAME's tests |
| `docs/design.md` | any screen, the practice method's rules, or the journal data model |
| `docs/data-model.md` | a journal model: why each exists, its faces, kept facts and the files beside the store |
| `scripts/CLAUDE.md` | a gate script, its test, or a data file a gate reads |
| `.claude/rules/ci-cd.md` | loads for `.github/**`: workflows, pins, required checks |
| `.claude/rules/build-tooling.md` | loads for `justfile`, `mise.toml`, `lefthook.yml`, `PracticeKit.xcodeproj/**`, `App/Version.xcconfig`, `App/Resources/Info.plist`, `TestPlans/**`, `scripts/**`: the project's settings and why |

A module that needs rules of its own (the audio engine's real-time
constraints, the pipeline's file atomicity) gets a `CLAUDE.md` beside it in
the change that creates it, and a row here.
