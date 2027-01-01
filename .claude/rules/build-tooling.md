---
paths:
  - "justfile"
  - "mise.toml"
  - "mise.lock"
  - "lefthook.yml"
  - "PracticeKit.xcodeproj/**"
  - "App/Version.xcconfig"
  - "App/Resources/Info.plist"
  - "TestPlans/**"
  - "Packages/*/Package.swift"
  - ".xcode-version"
  - "scripts/**"
  - "Tools/**"
---

# Build tooling

- **mise pins every tool exactly**, behind `minimum_release_age = "7d"`.
  After changing a pin, run `mise install` and commit `mise.toml`.
  `lockfile = true` makes `mise install` write `mise.lock`, each tool's
  checksums for the two CI platforms (`macos-arm64`, `linux-x64`), and
  mise keeps its install locks in `.mise/`; git ignores both. Committing
  the lockfile is the maintainer's call, a `build:` commit of its own
  that takes it out of `.gitignore`; filling it (`mise lock`) verifies
  each tool's build attestations against Sigstore, so it needs network
  access to `tuf-repo-cdn.sigstore.dev`. **gh is the exception**: it is
  the person's own install, signed in to their GitHub account, and the
  workflow's scripts need one recent enough for `gh pr checks --json`
  and `gh run list --commit`.
- **Xcode is pinned in `.xcode-version`** because mise cannot install it.
  Moving it is its own `build:` commit, and swift-syntax (`Tools/TestShape`)
  moves with it: its major version tracks the Swift toolchain (604 = Swift
  6.4).
- **`PracticeKit.xcodeproj` is the project, committed** in Xcode's JSON
  format (`project.xcproj`, Xcode 27 and later), with its shared scheme
  and workspace data; `xcuserdata/` stays out. Xcode writes it: change it
  in Xcode or with `xcrun xcodeproj`. An older branch's `just gen`
  writes `project.pbxproj` and `swift-files.xcfilelist` into the same
  folder. Git ignores them, but Xcode and `xcrun xcodeproj` refuse a
  project holding both formats, so `just build`, `just build-release`,
  `just xcode`, `just lint-targets` and the pre-commit hook on the
  project remove them first (`scripts/remove-generated-project.sh`).
  Info.plist keys are `INFOPLIST_KEY_*` build settings; a key with no
  such setting (Sparkle's) goes in `App/Resources/Info.plist`, which the
  build merges in. `App/Sources`, `App/Resources` and `App/UITests` are
  Xcode's synchronized folders: Xcode builds what is in them, and the
  project names the folder, never its files. A file outside them, like
  a license NOTICE names, is listed by its path.
- **Script phases stay in Xcode's script sandbox**
  (`ENABLE_USER_SCRIPT_SANDBOXING`), which lets a phase read only what it
  declares: the `Lint` target's phase lists its configurations and the
  Swift files in `lint-swift-files.xcfilelist`, which the scheme's build
  pre-action writes in the build folder before Xcode plans each build
  (`scripts/write-lint-file-list.sh`), so a Swift file is linted from the
  first build after it is added. A file a phase newly reads goes in its
  inputs, never a sandbox exception. A folder named as an input grants
  nothing inside it (tried 2026-12-25), so the list names each file.
- **`just` is the command runner.** Recipe names mirror the other repos'
  go-task names with `-` for `:` (`setup`, `test`, `test-cover`, `lint-*`,
  `fmt`, `check`), since `just` cannot use colons. A new gate becomes a
  `lint-*` recipe, joins `lint`'s dependencies, and runs in lefthook if it is
  fast enough for a commit, otherwise pre-push. A gate that reads a build
  product runs instead in, or right after, the recipe that builds it,
  which `check` or a test recipe depends on (`build-release`; `check-launch`,
  after `build`): a `lint-*` recipe reads the sources, and a build is
  minutes, not a commit's seconds. `just lint-just` checks the justfile's
  own formatting.
- **lefthook and CI run the same checks**, so a hook bypass only defers a
  failure. A hook gets a glob so it runs only on relevant staged files.
- **Coverage floors** (`coverage_min_*` in `justfile`) are regression
  guards; raise one deliberately, never automatically.
- **Warnings** fail CI and never a build here. With `CI=true`, as
  GitHub Actions sets it, a compiler warning is an error, Swift's and
  C's, in the app, both packages and `Tools/TestShape`; without it a
  warning stays one, so work in progress builds and runs. `CI=true just
  check` holds a branch to CI's rule; each switch changes every
  target's flags, so the build after it builds everything again. A pull
  request builds the Unit plan's tests and the Release app. The Debug
  app with its UI tests (`just build-ui-tests`, for the code only Debug
  compiles) is built by `just check` and by the UI parts, nightly and on
  a pull request labeled `ui-tests`: on a pull request's runner it took
  149 s, past the 2 minutes it was allowed (2026-12-29), so a warning
  only Debug compiles first fails the nightly run if `just check` was
  skipped.
  - The project sets `SWIFT_TREAT_WARNINGS_AS_ERRORS` and
    `GCC_TREAT_WARNINGS_AS_ERRORS` to `$(PRACTICEKIT_WARNINGS_AS_ERRORS)`
    for its own targets, `NO` there and `YES` from the justfile's
    `strict` on CI.
    The two set on xcodebuild's command line would reach the remote
    packages too, which Xcode builds with `-suppress-warnings`, and
    `-warnings-as-errors` beside it stops the build (Xcode 27.3,
    2026-12-29).
  - Each package's manifest reads `CI` itself and adds
    `treatAllWarnings(as: .error)` to its own targets: Swift, and the C
    and C++ that is this project's (`AccelerateFFT`, `FFTComparison`,
    `CSignalsmith`). Xcode and `swift build` both read it, so
    `release.yml`'s build is strict in the packages, though not in the
    app's targets: CI's `just build-release` has held the same code to
    the rule before a release.
  - Vendored code shows none, so no warning in it hides one of ours:
    LAME's sources build with `-w`, and Signalsmith's headers are
    `-isystem` paths. A warning group kept as a warning goes by name
    beside the setting that would make it an error, with its reason;
    none is kept today.

## The project, and why it is so

The reasons behind the project's settings, which its JSON can't hold.

- **Ad-hoc signing** (`CODE_SIGN_IDENTITY = -`, no team) until Developer
  ID is set up (CONTRIBUTING.md, *Releasing*).
- **The Debug build has a bundle identifier of its own**
  (`App/CLAUDE.md`, *Settings*); `scripts/check-app-settles.sh` refuses
  a Debug build that shares the released app's.
- **NOTICE, and the license texts it names**, are copied to
  `Contents/Resources/Licenses` at the paths it gives: LAME's LGPL and
  the MIT License ask that they go with every copy
  (`scripts/check-release-app.sh` checks). `scripts/check-notice.sh`
  (`just lint-notice`, and on every commit) holds NOTICE to the
  sources: each package a `Package.resolved` pins and each vendored
  folder is a component of it, with its SPDX license, supplier and
  source. `ModelNoticeTests` holds it to each model the app downloads
  (`ModelAsset.all`: only `ModelAsset.swift` can make one).
- **LAME is embedded** in the app's Frameworks, as the dynamic library
  `Pipeline` links, where a person can replace it (LGPL).
- **The app icon** is rendered from `App/Artwork/AppIcon.svg` by
  `scripts/make-app-icon.sh`.
- **`App/Resources/Info.plist`** holds the keys with no
  `INFOPLIST_KEY_*` setting, which the build merges into the generated
  Info.plist. Xcode's `AddInfoPlist` rewrites the file without its
  comments, so their reasons are here:
  - **Sparkle's keys**: the appcast's address, and the public EdDSA key
    from the `SPARKLE_PUBLIC_KEY` build setting, which the release
    workflow fills from the maintainer's secret. A build without it,
    every one but a release's, has updates turned off.
  - **`NSAutoFillRequiresTextContentTypeForOneTimeCodeOnMac`**:
    AutoFill's one-time-code suggestions only in a field that asks for
    them, and none here does. A goal, a name or a note has nothing for
    it to suggest, and its window took key focus from the field as the
    person typed.
- **Xcode's templates write no one's name**
  (`xcshareddata/IDETemplateMacros.plist`): an empty `FILEHEADER` leaves
  a Swift file's header a bare `//`, and an empty `FULLUSERNAME` leaves
  the name out of the "Created by" line a shell script, a property list,
  a privacy manifest or a strings file begins with (tried 2026-12-25 on
  the owner an Instruments package's target template fills in with
  it). They otherwise write the person's full name, and the
  repository is public. `scripts/check-privacy.sh` refuses a "Created
  by" line with a name and a date in any comment anyway.
- **No target bundles Markdown** (`EXCLUDED_SOURCE_FILE_NAMES = *.md`,
  set for the whole project): a synchronized folder copies each file in
  it that isn't code into the bundle, so a `CLAUDE.md` beside the app's
  code would ship. `scripts/check-release-app.sh` refuses an app that
  holds one; `scripts/needs-ui-tests.sh` counts on it.
- **`UITestQuitSignal.swift`**, the notification a UI test has the app
  quit by, is compiled into both the app and the UI tests, so its name
  lives in one place (`App/UITests/UITestCase.swift`). It is in the UI
  tests by an exception on `App/Sources`, as Xcode's Target Membership
  box writes it.
- **The version** lives in `App/Version.xcconfig`, which every
  configuration is based on (`.claude/rules/ci-cd.md`).
- **`Lint`**, an aggregate target, runs SwiftLint and swift-format in a
  Debug build, so ⌘B and the Xcode MCP's `BuildProject` show their
  findings with the compiler's (`scripts/lint-build-phase.sh`). It is a
  target of its own that the app doesn't depend on, so the lint runs
  beside the compile and a release builds the same app; its phase's
  inputs are what the sandbox lets it read and what reruns it.
- **The scheme** builds the app for running, profiling, analyzing and
  archiving, not for testing (the unit tests need only the packages,
  and the UI tests' target builds the app it depends on), and `Lint`
  only for running, as ⌘B and `BuildProject` do. It names the app as
  the executable to run and profile.
- **The `Unit` test plan**, the default, runs every test target of
  `Packages/PracticeKit` and `Packages/LAME` with code coverage
  (`scripts/check-test-plan.sh` holds it to them), for ⌘U and the gate
  alike: `just test` and `just test-cover` build its tests once
  (`build-for-testing`) and run them (`test-without-building`), and `just
  test-disk-images` runs its two suites from that build. The coverage
  floors read the run's profile with llvm-cov, for its regions
  (`scripts/package-coverage.sh`). `Tools/TestShape`'s tests stay out: a
  plan runs only the targets of packages the project references, and
  referencing that lint tool would make every resolve of the app's
  packages fetch swift-syntax too; `just test` runs them.
- **The `ThreadSanitizer` test plan** runs the tests whose code crosses
  threads under Thread Sanitizer, nightly on CI (`just test-tsan`,
  `.claude/rules/ci-cd.md`), with coverage off. It is in the scheme but
  never its default, so ⌘U doesn't wait for an instrumented build.
  `scripts/check-test-plan.sh` holds it to the packages' test targets,
  each whole, with the sanitizer on.
- **The `UI` test plan** runs only on purpose (`just test-ui-only`, `just
  test-ui`), one run at a time on the Mac: the recipes build first, then
  wait for `scripts/with-ui-lock.sh`'s lock, the Mac's for this user in
  `/tmp`, refuse a locked screen, and keep each run's result bundle in
  `tmp/ui-results/` (skill `ui-tests-local`). It runs:
  - with coverage of the app's own code while the tests drive it, read
    by `scripts/check-app-coverage.sh`;
  - with XCTest's own screen captures off: a screenshot before and
    after every click and key cost three quarters of a second a test.
    A test that fails attaches its window instead
    (`App/UITests/UITestCase.swift`);
  - with screenshots, not a screen recording of every test, if captures
    are ever turned on again: on CI's virtual display the recorder
    stopped answering, and every test after it hung waiting to start one;
  - with a three-minute limit a test: one that runs past it has hung
    (the slowest takes about one on CI), and fails on its own, with a
    spindump of the app in the result bundle, instead of holding the
    whole run until the job's limit.
