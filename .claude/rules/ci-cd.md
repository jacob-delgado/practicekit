---
paths:
  - ".github/**"
---

# CI/CD (`.github/`)

- **Least privilege.** Every workflow starts from `permissions: contents:
  read` (or `{}`) and grants write scopes per job. Every checkout sets
  `persist-credentials: false` unless the job pushes.
- **Every external action is pinned** to a 40-character commit SHA with a
  `# vX.Y.Z` comment (`scripts/check-action-pins.sh`, in `just lint`). Reuse a
  SHA the other repos already vetted before introducing a new one. Local
  actions (`./.github/actions/…`) are exempt; what they `uses:` is not.
- **Untrusted values reach `run:` through `env:`**, never interpolated into
  the script (zizmor checks).
- **`ci-gate` is the one required check.** A new job in `ci.yml` goes in its
  `needs:`; a job may be skipped only if `ci-gate` says so by name
  (`commit-lint` is pull-request-only; the macOS `test` and `codeql-swift`
  only when `scope` decides a light run; `ui-test` and `ui-coverage` only
  when `scope` decides the UI suite needn't run; `thread-sanitizer` only
  when the run isn't nightly).
- **The UI tests run in parts.** `ui-test` is a matrix of runners, each
  running the suites `scripts/ui-test-shard.sh` deals it, and `ui-coverage`
  checks the app's coverage across all the parts. To change how many,
  change the matrix; the shard count follows `strategy.job-total`. The
  suites are dealt by the seconds each took on CI
  (`scripts/ui-test-seconds.txt`); when one part runs minutes longer than
  the others, refresh that file from a passing run's `ui-test-seconds-*`
  artifacts, as its header says. A part whose runner's window server
  froze stops itself within two minutes and says so
  (`scripts/run-watching-window-server.sh`). `rerun-frozen-parts.yml`
  then reruns the run's failed jobs when such parts are its only
  failures, twice at most (`scripts/rerun-frozen-parts.sh` decides): it
  runs on `workflow_run` with main's code alone, never reruns a fork's
  run, whose annotations the fork's code wrote, and never a run whose
  branch has a newer commit, whose run the rerun would cancel through
  the concurrency group. It never sees release-please's pull request:
  a run of CI whose actor is github-actions[bot] starts no
  `workflow_run` (`rerun-frozen-parts.yml` says how that was found).
  `App/CLAUDE.md` (*When a UI test fails*) says how to tell a freeze
  from the app's fault, and which runs a person still reruns by hand.
- **Stacks run the macOS jobs at their ends.** `scope` runs lint and the
  unit tests on `main`, on a pull request onto `main` (a stack's bottom)
  and on one labeled `full-ci` (its top, which holds every commit). Label
  a stack's top PR `full-ci` after `gh stack submit`; the PRs between run
  the Linux checks.
- **The UI suite runs nightly on `main`, and on a pull request only when
  it is labeled `ui-tests`,** or is release-please's, which runs it as if
  labeled: its run is the app's last check before a release. GITHUB_TOKEN
  opens that pull request, so its runs wait for the maintainer's "Approve
  workflows to run". `scripts/ci-scope.sh` decides what `scope` runs,
  tested against each kind of run (`ci-scope_test.sh`), the release pull
  request by its branch in this repository, never a fork's branch of
  that name. A pull request's UI check is the touched
  screens' suites, run on the Mac before it is pushed (root `CLAUDE.md`,
  *Testing*); its CI is lint, the unit tests and the scans, so the
  app's UI coverage floor (`ui-coverage`) is checked only where the
  suite runs. Why: on 2026-12-23 and 24 a part froze on its runner's
  window server (`AppleParavirtGPU`) in most pull request runs, and each
  freeze held the merge for a forty-minute rerun. It began as a trial
  over five pull requests (#551, #554, #558, #555, #562), to end if the
  nightly run found more than one failure the local runs missed; none
  had when the maintainer kept it, for now, on 2026-12-24, after one
  nightly run that tested two of them.
  Label a pull request `ui-tests` as it opens for a change whose UI may
  differ on CI's macOS 27.0.x (the journal's rollbacks, a layout near
  CI's 1024-point window): any label added to an open pull request
  cancels its run and starts another, and a green `ci-gate` from before
  the label still shows until the new run's `ci-gate` reports, so merge
  only on that one. The label runs the suite unless the pull request
  changes only documents (Markdown, or anything in `docs/`:
  `scripts/needs-ui-tests.sh`), counting a renamed file's old path; a
  stack's top lists its files against the pull request below, so label
  its bottom too. A
  pull request retargeted onto `main` (its base merged) runs nothing
  until it's pushed, and `ci-gate` doesn't require it to be current:
  rebase it on `origin/main`, push, and merge on that run. `main` runs
  the suite nightly, to find what the local runs missed and two changes
  that passed alone and break together; check the last nightly run
  before merging (`gh run list --workflow ci.yml --event schedule
  --branch main --limit 1`), since `ci-gate` doesn't. A red one's root
  cause is fixed before anything else merges; once that fix is on
  `main`, other work merges without waiting for the next nightly, naming
  the commit that fixed it. A failure whose cause isn't found holds
  every merge. A frozen nightly part is rerun
  whatever has merged since (`scripts/rerun-frozen-parts.sh`). `App/CLAUDE.md` (*When a
  UI test fails*) says where a failure's reason and pictures are. Start a
  run by hand (`workflow_dispatch`) only on `main` or a branch with no
  open pull request: on a pull request's branch its `ci-gate`, which skips
  commit-lint, reports on the same commit as the pull request's own.
  Never on a push, since a run there held the macOS runners while the
  next pull request waited.
- **CodeQL's Swift scan is `ci.yml`'s `codeql-swift`,** after `test` on the
  runner it frees, so it never holds a macOS runner a UI part is waiting
  for. It runs wherever `test` does: `main`, nightly, and a pull request
  onto `main` or labeled `full-ci` (a stack's ends), so every change is
  scanned before it merges. On macOS 27 the job warns that traced analysis
  isn't supported, yet it still extracts and runs its rules; its last step
  fails a scan that extracted next to nothing
  (`scripts/check-codeql-extraction.sh`, its floor in `ci.yml`).
  `codeql.yml` scans the workflows on every pull request and weekly. Moving
  a CodeQL job to another workflow or job id starts a new code-scanning
  configuration: the old one stays on `main` as stale until it is deleted in
  the repository's code scanning settings.
- **Thread Sanitizer runs nightly** (`thread-sanitizer`): the tests
  whose code crosses threads, the `ThreadSanitizer` test plan's
  (`TestPlans/`), built instrumented, a build of their own. Every pull
  request would wait for that build; one night's delay costs a race
  nothing it can't afford. A run started by hand runs it too, with the
  UI suite, where such runs are allowed (above); `just test-tsan` runs
  it here. It follows `codeql-swift` onto the runner the scan frees.
  - A report stops the test process, so every test still running in it
    fails as a crash; the report itself is in the result bundle's test
    output, which the job's last step prints (no artifact is kept), and
    locally in `tmp/thread-sanitizer.xcresult`.
  - A report is a race in the code: the run stays red for a person
    (`rerun-frozen-parts.sh`), and, as any red nightly, holds merges
    until its cause is fixed. Never rerun it to green: the sanitizer
    sees a race only on the runs whose timing shows it, so a rerun that
    passes says nothing. Where a nightly run's frozen UI parts are
    rerun by hand beside a failed Thread Sanitizer job, rerun those
    jobs alone (`gh run rerun <run> --job <id>`), not `--failed`.
  - No report is suppressed without its reason and the maintainer's
    agreement; none is today. It stays if it runs clean in reasonable
    time: under 30 minutes, and no report it can't explain, over its
    first five nights (#526); its 40-minute limit only stops a hang.
  - Which tests it runs is the plan's choice: a test whose code crosses
    threads goes in it (`Packages/PracticeKit/CLAUDE.md`, *Tests*), and
    `just lint-testplan` holds what it names to the packages' test
    targets, each whole, with the sanitizer on.
- **macOS jobs run on the `xcode-27` runner** (macOS 27; `macos-latest` is
  still macOS 26 with Xcode 26) and use `.github/actions/setup-macos`, which
  selects the Xcode `.xcode-version` pins and then installs mise tools; pass
  `install_args` to install only what the job runs. Two of the
  release's jobs select the pinned Xcode with setup-macos's first step
  alone, and install no mise tool: `build`, which runs only `xcodebuild`
  and the repository's bash scripts (`Lint` does nothing in Release,
  and the scheme's build pre-action needs only bash and git; the SBOM
  is made with macOS's own jq, `/usr/bin/jq`, which the step names in
  `JQ`, as the runner's `PATH` may put Homebrew's first), so no outside
  tool or cache feeds a
  release build or what it says it ships; and `sign-attest`, which
  holds the update signing key, so no mise tool runs beside it. Moving `.xcode-version` to a new major means moving the
  runner label with it. The unit job says its macOS (`sw_vers`) first,
  before checkout, and warns when it isn't 27.0.x, the image's OS today,
  whose SwiftData shows the journal's 27.0.x rules; 27.1 and 27.2 are
  untested (`Sources/Journal/CLAUDE.md`, *Writes and reads*). It never
  fails for that, so a new image keeps CI green, and the warning says
  those checks may then run nowhere.
- **mise's own version** is pinned on each `jdx/mise-action` step; move all
  copies together.
- **Timeouts and concurrency** on every job and workflow.
- **Releases** (release-please, the DMG, Sparkle's appcast) are the
  maintainer's to publish: Claude may prepare workflow changes, but never
  merges a release PR, pushes a tag, dispatches a release run, or touches a
  signing secret. The flow: `release-please.yml` keeps a release PR open
  from Conventional Commits on main; when the maintainer merges it, the gate
  runs and `scripts/release/push-release-tag.sh` tags the commit and
  dispatches `release.yml`. Its release page, which Sparkle's update
  window shows, opens with what someone updating does first, for a
  version that needs it (`scripts/release/before-you-update/<version>.md`,
  the maintainer's words), then how to install
  (`scripts/release/install-notes.md`), above the generated changes.
  The app's version lives in `App/Version.xcconfig`
  (`MARKETING_VERSION`, annotated `x-release-please-version`), the base
  of the project's configurations, since Xcode drops comments from
  `project.xcproj` when it saves. Set it nowhere else: a value in the
  project or a target overrides the file's.
