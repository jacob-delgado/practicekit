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

When Xcode's MCP server is connected (`xcrun mcpbridge`, or Apple's Claude
Code plugin from `xcrun agent plugin path --plugin-format claude`), build, read diagnostics and
render previews through it: it answers with structured errors and a picture
of the view instead of a build log. `just` stays the gate. The tool names
below are the ones Xcode 27.3's headless server lists; the window-based
ones for attended mode come from Xcode's own files, unseen here. Check a
name against the server's tool list before relying on it or writing it
down.

- **Open the project first**: `XcodeOpenWorkspace` with the absolute path
  of `PracticeKit.xcodeproj`. With Xcode's headless server running
  (`xcrun mcp-server status`), as on the maintainer's Mac, the
  first such call asks the person to approve the agent and the project's
  folder; until then the other tools refuse, saying so, and `just xcode`
  opens the project without approving anything. The approval is kept:
  `xcrun mcp-server status` lists it. Pass the `workspaceIdentifier` it returns (`XcodeListWorkspaces`
  lists it again) to each tool that takes one. Without the headless server
  the tools work on Xcode's windows instead (`XcodeListWindows`, a
  `tabIdentifier`). Keep only this project open. If it refuses the
  project for "multiple project definition files", an older branch's
  `just gen` left `project.pbxproj` beside it:
  `scripts/remove-generated-project.sh` removes that, as every `just`
  recipe that builds, opens or reads the project does first.
- **Change the project with Xcode's tools.** `PracticeKit.xcodeproj` is
  committed in Xcode's JSON format, and Xcode writes it. Create and
  move files with ordinary edits: `App/Sources`, `App/Resources` and
  `App/UITests` are synchronized folders, so Xcode builds what is in
  them with no change to the project. The server has no tools to read
  or edit a source file; use the ordinary file tools. For the project:
  - **A target's build setting**: `UpdateTargetBuildSetting`, which
    sets it for every configuration. For one configuration (the Debug
    bundle identifier) or the whole project: `xcrun xcodeproj setting
    set`, Apple's command-line tool, with `--config`, or without
    `--target`.
  - **An Info.plist key**: `AddInfoPlist`. It writes the key's
    `INFOPLIST_KEY_*` setting where Xcode has one, and rewrites
    `App/Resources/Info.plist` either way, dropping its comments; the
    reasons for that file's keys are in `.claude/rules/build-tooling.md`.
  - **An entitlement, a file's compiler flags, a file out of a target**:
    `AddEntitlement`, `UpdateFileCompilerFlags`, and `XcodeRM`, which
    moves what it removes to the Trash.
  - **A new target**: `XcodeNewTarget`, with `organizationIdentifier:
    io.github.jacob-delgado`. Its templates set what the project sets
    once, so unset on the new target, with `UpdateTargetBuildSetting`
    and no value, `MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`,
    `MACOSX_DEPLOYMENT_TARGET` and `SWIFT_VERSION` (`just lint-targets`
    refuses them), and `CODE_SIGN_STYLE`, `SDKROOT` and
    `SUPPORTED_PLATFORMS`. Move its folder from the repository's root
    into `App/`. It may make the new target's scheme the active one:
    its answer's `activeSchemeName` says, and `XcodeSwitchScheme` goes
    back to `PracticeKit`. A UI test target goes in
    `TestPlans/UI.xctestplan`; the Unit plan holds only the packages'
    (`just lint-testplan`).
  - **A build phase, or a file outside the synchronized folders**:
    `xcrun xcodeproj` (`xcrun xcodeproj --help`).
  - **A synchronized folder's file in a second target** (an exception,
    as `UITestQuitSignal.swift` has): Xcode's Target Membership box, in
    the File inspector. Neither the server nor `xcrun xcodeproj`, which
    reaches only a folder's direct children, writes one; unattended,
    edit `membership-exceptions` by hand, in the existing one's form.
  - **The scheme and the test plans**: Xcode's scheme and test plan
    editors. Neither the server nor `xcrun xcodeproj` edits them;
    unattended, edit the file by hand.
  - **By hand**, where no tool reaches. After a hand edit of
    `project.xcproj`, let Xcode save it once before committing: set
    any setting and unset it again, with `UpdateTargetBuildSetting` or
    `xcrun xcodeproj setting set` and `unset`. The committed file is
    then in Xcode's own form, and the next tool's diff holds only its
    change.
- **Read the project's diff after each change** (`git diff
  PracticeKit.xcodeproj`): it holds the change and nothing else. A tool
  called while Xcode reloads the file, after `xcrun xcodeproj` or an
  edit by hand, can answer `{}` and change nothing; the diff shows it.
  Xcode drops comments from `project.xcproj` when it saves, so a
  setting's reason goes in `.claude/rules/build-tooling.md` (*The
  project, and why it is so*). The repository is public: leave
  Signing's Team and the project's Organization empty. Xcode's templates
  write no one's name here: the project's `IDETemplateMacros.plist`
  empties the header and the full name they fill in. `just lint-privacy`
  refuses all three, a "Created by" line in any comment too.
- **After each change**: `BuildProject`, which lists the errors, then
  `GetBuildLog` with `severity: warning`; fix every error and new warning
  before the next change. A Debug build runs SwiftLint and swift-format
  too (the `Lint` target, `scripts/lint-build-phase.sh`), so their
  findings come back with the compiler's, as warnings at their lines:
  they never stop a build or a run, and `just lint` stays the strict
  gate. The scheme's build pre-action lists the Swift files the phase
  reads as each build begins, so a new file is linted from its first
  build. `XcodeRefreshCodeIssuesInFile` reads one file's diagnostics
  without a build.
- **A view change is looked at, not assumed**: `RenderPreview` the view's
  previews (`App/CLAUDE.md`, *Previews*), open the image, and check it
  against the HIG before calling the change done.
- **Tests run from the scheme's test plans** (`TestPlans/`). `Unit`, the
  default, holds every test target of the packages, PracticeKit's and
  LAME's, with code coverage: ⌘U, `RunAllTests` and `RunSomeTests` run
  it, and `GetCodeCoverage` reads the last run's coverage. Its overall
  figure counts the test files too, so it isn't the number the floors in
  `justfile` hold (`just test-cover` gives that): ask it about one file,
  with `files:` and the end of the file's path. `XcodeListTestPlans`
  lists the plans and which is active, and `XcodeSwitchTestPlan` changes
  it for good, so switch back to `Unit` after. `GetTestList` lists the
  active plan's tests once a `BuildProject` with `buildForTesting` has
  built them. A test target added to either package goes in
  `TestPlans/Unit.xctestplan` too: `just lint-testplan` fails until it
  does.
- **The gate runs the same plan**: `just test` and `just test-cover`,
  and CI, build the `Unit` plan's tests with `xcodebuild` and run them,
  as ⌘U does, its result bundle in `tmp/unit-tests.xcresult`: `-quiet`
  says only that a test failed, and `xcrun xcresulttool get
  test-results summary --path tmp/unit-tests.xcresult | jq
  .testFailures` says why, as CI's *Show unit test failures* step does.
  `just test-cover` then holds PracticeKit's code to the floors, from
  the run's profile, by llvm-cov, which counts regions as well as lines
  (`scripts/package-coverage.sh`). Only tools stay on `swift test`:
  TestShape, which no plan holds, `just journal-shape` and `just
  journal-timings`. A guard that failed under load (#529), a one-minute
  limit on a read that yields between its slices, counted every other
  main-actor test's turn too: the read takes half a second alone. It
  now stops a lost cursor by what it reads. A time limit guards only a
  wait that might never end, never work that yields to other tests,
  and it allows for the whole target's run, as a target's tests start
  together (`Packages/PracticeKit/CLAUDE.md`, *Tests*). One that fails
  in a full `RunAllTests`: read what it guards. A limit on work comes
  out, as the read's did; one on a wait gets room, as PipelineTests'
  did. Run its suite with `RunSomeTests`, and let `just test-cover`
  decide.
- **The `ThreadSanitizer` plan runs through `just test-tsan`**, nightly
  on CI: the tests whose code crosses threads, instrumented, a build of
  their own (`.claude/rules/ci-cd.md`). Switch to it in Xcode only to
  chase a report.
- **The `UI` plan runs only through `just test-ui-only`**, never through
  `RunAllTests` or `RunSomeTests`: the whole suite takes over an hour and
  a half and holds the screen (*Testing*), and the recipe first checks
  that the app settles after launch, which Xcode's tools don't. Before
  `RunAllTests`, check with `XcodeListTestPlans` that `Unit` is active.
- **Done means what *Testing* says**: `just check`, and for a change a person
  can see, the touched screens' UI suites. Xcode builds into its own
  DerivedData, apart from `just`'s, and lints only Swift: the other gates
  run in `just lint`. A rendered preview shows a view, not that it
  settles or works.
- **2027 SDK APIs postdate most training data.** Load Apple's
  `swiftui-whats-new-27` and `swiftui-specialist` skills (prefixed
  `xcode-integration:` from the plugin) before using a new API, or check it
  with `DocumentationSearch`; don't write one from memory.
- **Unattended sessions**: builds, unit tests and previews run with the
  screen locked; UI tests do not, so don't start them unless told the Mac is
  set up for it, and report a change whose UI suites didn't run, here or
  on CI, as unverified, not done. If a tool hangs or refuses as a session starts,
  Xcode is waiting for the person to approve the agent: say so instead of
  retrying.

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
