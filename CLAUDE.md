# CLAUDE.md

The rules every session needs, and pointers to the rest: an area's rules
beside its code or in `.claude/rules/`, procedures in `.claude/skills/`,
reviewers in `.claude/agents/` (index at the end). Read an area's guide
before your first edit there.

## What this project is

PracticeKit is a native macOS app (SwiftUI, Swift 6) for a novice guitarist
to practice along with recorded songs. It separates a song into drums,
bass, other (where the guitar lives) and vocals, then plays the four stems
live with per-instrument faders, mute and solo, A-B loops, a speed trainer,
slow-down and transpose without changing pitch or tempo, and automatic
correction of recordings that are slightly off A440. It also exports fixed
practice mixes for other players. The library's layout is the app's own
(ARCHITECTURE.md, *The library on disk*).

It runs on macOS 27.0 and later, on Apple silicon only: no availability
fallbacks, no Intel slice, and the minimum isn't raised without the
maintainer. It ships as one ad-hoc-signed DMG on GitHub Releases with
Sparkle updates: a user never needs Homebrew, Python or the Terminal.
Separation runs Demucs `htdemucs_ft` natively on Core AI (GPU);
time-stretching is Signalsmith Stretch; MP3 export links LAME. The evidence
behind each choice is in `spikes/*/REPORT.md`, and ARCHITECTURE.md is the
map.

The GitHub repository is `jacob-delgado/practicekit`.

## Common commands

The toolchain is pinned in `mise.toml` (Xcode in `.xcode-version`). After
cloning: `mise trust && mise install && just setup` (CONTRIBUTING.md,
*Setting up*).

| Command | Does |
| --- | --- |
| `just` | every recipe, with descriptions |
| `just run` | build and open the app |
| `just test` | unit tests (the packages and TestShape) and the gate scripts' tests |
| `just test-ui-only LearnUITests` | the named UI suites, one run at a time on the Mac |
| `just lint` / `just fmt` | every `lint-*` recipe / format everything in place |
| `CI=true just check` | **the full gate**, as CI runs it, warnings failing (UI tests separately) |
| `just watch-pr <pr>` | wait for a pull request's CI to fail, restart or end |

## Working agreement

Prescriptive defaults. Override only when the user explicitly asks.

- **Established best practice outranks a convention written here.** Where
  the platform differs, follow it and rewrite the rule in the same change.
  A rule stays strict only when its reason holds here; say the reason.
- **Best, not fastest; the standard API first.** Choose by quality and say
  the criterion; never skip a review, a red-first test or the touched UI
  suites to save time. Use a framework's public, documented API, and when
  a probe shows that route closed, other public API, never a workaround.
- **Outline first.** For a task that would touch more than ~3 files or
  restructure a module, outline the approach and wait for confirmation. Small
  changes and Boy Scout improvements need no ceremony.
- **Decide what is yours; ask what is the maintainer's.** Change anything
  a principal engineer would call better; a big move rides its planned
  section. An unmade product or release decision is a question, with a
  recommendation, asked after starting the work that doesn't wait on it.
- **A settled decision becomes a rule where it is enforced**: the product
  decision in `docs/design.md`, a lint rule or test where a machine can
  hold it (red first), at most a one-line pointer in a `CLAUDE.md`.
- **Never commit to `main`.** Every change lands through a branch named for
  its main commit type (`feat/<slug>`, `fix/<slug>`, `docs/<slug>`) and a pull
  request with a green `ci-gate`. Rebase on `origin/main`; never merge it in.
  `main` merges by rebase, so every commit lands as written.
- **Commit in logical chunks.** One logical change per commit; a pull request
  usually holds several. Conventional Commits, subject ≤ 72 characters, body
  wrapped at 72 saying why (CONTRIBUTING.md, *Commit messages*).
- **Reviewed before the first push.** Every pull request gets its review
  panel on the gated tip before it is pushed (skill `review-panel`).
- **Do not bypass a hook to land work.** `LEFTHOOK=0` exists for genuine
  emergencies; a failing hook is the hook working. Fix the cause.
- **No backwards compatibility before 1.0.** No shims or deprecated paths.
  A breaking change is `type(scope)!:` with a `BREAKING CHANGE:` footer.
- **Stored data decides what comes before 1.0.** A feature that changes
  stored data (the journal, a song's files, a report or its reply) goes in
  a release before 1.0, on the roadmap (#614), as after 1.0 the journal
  only grows (`docs/data-model.md`); any other waits for after 1.0 unless
  the maintainer says otherwise. One feature per release.
- **A minor release's follow-ups ship in its patch.** Follow-ups and nits
  written while 0.x.0 is built are fixed in 0.x.1 before it ships; one
  written during a patch, in that patch; one that changes stored data waits
  for the next minor. Why: findings parked for "later" piled up. What only
  a person can check is checked on the release build before the patch
  ships (skill `release-prep`).
- **Releases are the maintainer's to publish. Claude prepares, never ships.**
  Claude may write commits that feed a release, but must not, without an
  instruction naming that exact action in the moment, merge a release PR,
  push a `v*` tag or run a release workflow. Claude never creates, reads,
  prints or sets a signing key (the Sparkle EdDSA key, a Developer ID
  certificate) and never approves a release environment.
- **Scratch files** go in `tmp/` (gitignored) or the session scratchpad,
  never elsewhere outside the repo; a restart wipes the scratchpad, so
  notes a later session needs go in `tmp/notes-<issue>/`. Copyrighted audio
  (songs, renders, stems) lives only there and is never committed.

## Code, in every language

- **Names reveal intent without a comment**; a name that needs one is
  wrong. No single-letter names outside short loops. **A function does one
  thing**: if describing it needs "and", extract. **Comments**: none by
  default; only a non-obvious WHY.
- **Swift** follows `.claude/rules/swift.md` (style, design principles,
  code smells, tests), which loads with any Swift file; **shell** follows
  `scripts/CLAUDE.md`. **American English** everywhere (`typos`).
- **File length**: 500-line soft target, 800 hard ceiling, 700 for a test
  (`scripts/check-file-length.sh`). Past 500, a file usually holds more
  than one concern.
- **State machines are declared**: modes as an `enum` with associated
  data, never inferred from bools or optionals (`.claude/rules/swift.md`).
- **Errors**: never swallow one. Surface it where it can be handled, and in
  the UI as a plain sentence with a recovery action, never raw error text.
- **Composition over inheritance. DRY with the rule of three. YAGNI, hard
  line**: no speculative protocols, no "just in case" code, no
  backwards-compat shims. **Boy Scout Rule**: every file you touch leaves
  better, as its own commit.

## Testing

**TDD for features and fixes.** Red first: a failing test that reproduces the
bug or states the behavior, watched failing for the right reason; then the
smallest change that passes; then refactor if it earns it. For a bug fix the
reproducing test is the most valuable part of the commit. Exempt: typos,
docs, formatter passes, dependency bumps, config-only changes, scaffolding.

**Before declaring any task done**, run `CI=true just check`, and for
anything a user can see, the UI suites of the screens it touches (skill
`ui-tests-local`). The whole UI suite takes over an hour and a half and
holds the screen, so CI runs it nightly on `main` and on a pull request
labeled `ui-tests` (`.claude/rules/ci-cd.md`); run `just test-ui` locally
only to chase what CI found. A red nightly run is fixed before anything
else merges. Never present work as complete while the build is red; say
what's broken and why. A change whose UI suites didn't run is unverified,
not done.

## Working through Xcode

When Xcode's MCP server is connected, build, read diagnostics and render
previews through it (skill `xcode-mcp`); `just` stays the gate. The project
file is Xcode's: change it with Xcode's tools. A view change is looked at in
a rendered preview, not assumed. The `UI` test plan never runs through
Xcode's test tools: before `RunAllTests`, `XcodeListTestPlans` must show
`Unit` active. Unattended, builds, unit tests and previews run with the
screen locked, UI tests don't; a tool that hangs or refuses as a session
starts means Xcode is waiting for the person to approve the agent: say so.

## UX: Apple's Human Interface Guidelines are binding

The app must feel like a Mac app and be simple for someone who has never
used audio software. Follow the
[Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/)
first; `App/CLAUDE.md` turns them into this app's rules. Start from [Designing for macOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos), [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility), [Keyboards](https://developer.apple.com/design/human-interface-guidelines/keyboards),
[The menu bar](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar), [Toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars), [Sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars), [Sliders](https://developer.apple.com/design/human-interface-guidelines/sliders),
[SF Symbols](https://developer.apple.com/design/human-interface-guidelines/sf-symbols), [Dark Mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode) and [Onboarding](https://developer.apple.com/design/human-interface-guidelines/onboarding).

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
  it; LGPL only as a separate dynamic library (LAME). Every bundled
  component and downloaded model goes in NOTICE in the same change
  (`just lint-notice`, `ModelNoticeTests`); its list of allowed licenses
  grows only by approval.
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
| `Packages/PracticeKit/Sources/AudioEngine/CLAUDE.md` | playback, the click (its hand-off in `Sources/Metronome` too), takes, the rig, the tuner's input and tone, or wiring any engine: what the audio threads may do and how state reaches them |
| `Packages/PracticeKit/Sources/Journal/CLAUDE.md` | a journal model, how the journal opens, a journal write or read, Progress's tempo chart, or the switch of who's practicing |
| `Packages/PracticeKit/Sources/Pipeline/CLAUDE.md` | import or export: writing into the library, what may be deleted or replaced, save turns and the sweep, adding an import failure, closing the export sheet |
| `Packages/PracticeKit/Sources/PracticeVocabulary/CLAUDE.md` | a value the journal stores and every module shares |
| `Packages/PracticeKit/Sources/Practice/CLAUDE.md` | the flash cards' state machines, and Today's and the session's the app holds |
| `Packages/PracticeKit/Sources/Quiz/CLAUDE.md` | the Daily Quiz's run and results |
| `Packages/PracticeKit/Sources/Reports/CLAUDE.md` | a report's or reply's file format: what raises its version |
| `Packages/LAME/CLAUDE.md` | anything in `Packages/LAME`, and which targets may use LAME's code (`ThirdParty/README.md`: updating it) |
| `docs/design.md` | any screen, the practice method's rules, or a product decision: search it for the section you need (`grep -n '^#' docs/design.md`), never read it whole |
| `docs/data-model.md` | a journal model: why each exists, its faces, kept facts and the files beside the store |
| `scripts/CLAUDE.md` | a gate script, its test, or a data file a gate reads |
| `.claude/rules/ci-cd.md` | loads for `.github/**`: workflows, pins, required checks |
| `.claude/rules/build-tooling.md` | loads for `justfile`, `mise.toml`, the project, test plans, `scripts/**`, `Tools/**`: the project's settings and why |

Skills (`.claude/skills/`), the procedures: `land-batch` (plan to merged),
`review-panel` (reviews before the first push), `ui-tests-local`,
`xcode-mcp`, `release-prep` and `issues`. Reviewer agents
(`.claude/agents/`): `review-code`, `-hig`, `-student`, `-teacher`,
`-music`, `-data-engineer`, `-dba`, `-cold-start`, `-audio`, `-architect`.

A module that needs rules of its own (the audio engine's real-time
constraints, the pipeline's file atomicity) gets a `CLAUDE.md` beside it in
the change that creates it, and a row here.
