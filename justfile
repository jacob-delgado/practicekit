# Run inside the mise environment (`mise install` provisions every tool).
# `just` with no arguments lists every recipe with its description.

set shell := ["bash", "-euo", "pipefail", "-c"]

package := "Packages/PracticeKit"
# The GitHub repository, as an SBOM names where the app is released.
repository := "jacob-delgado/practicekit"
# Build output. A clone in ~/Desktop, ~/Documents or ~/Downloads, which macOS
# protects, makes the UI-test runner ask for folder access on every build;
# point PRACTICEKIT_DERIVED_DATA outside them (CONTRIBUTING.md).
# `.noindex`: Spotlight skips the folder, so indexing a fresh build does not
# slow the app's launch past XCTest's limit ("does not have a process ID").
derived_data := env("PRACTICEKIT_DERIVED_DATA", "tmp/DerivedData.noindex")
# Coverage floors for the package's Sources: a guard against regressions, not
# a target. Logic that talks to AVAudioEngine, Core AI or the file system is
# tested through seams, and what cannot be reached without the real hardware
# is left to UI tests rather than contorted to hit a number. Raise a floor
# deliberately when real coverage has grown past it.
coverage_min_lines := "80"
coverage_min_regions := "70"
# The app's own code (App/Sources), as the UI tests exercise it.
app_coverage_min_lines := "80"
# The app the UI tests launch, as the system shows it running.
app_executable := derived_data + "/Build/Products/Debug/PracticeKit.app/Contents/MacOS/PracticeKit"
# On CI (CI=true, as GitHub Actions sets it) a compiler warning fails the
# build; here it stays a warning, so work in progress still builds. The
# project's own targets turn it on through their setting of their own, so
# that it never reaches a remote package, and each package's manifest reads
# CI itself (.claude/rules/build-tooling.md, *Warnings*).
strict := if env("CI", "") == "true" { "PRACTICEKIT_WARNINGS_AS_ERRORS=YES" } else { "" }
xcodebuild := "xcodebuild -project PracticeKit.xcodeproj -scheme PracticeKit -destination 'platform=macOS' -derivedDataPath " + derived_data + " " + strict
# The unit tests' result bundle: what failed, and why.
unit_results := "tmp/unit-tests.xcresult"
# The UI suite's test plan: the scheme's default plan is the unit tests', so
# every UI run names it. It fails a UI test after three minutes, with a
# spindump, unless its runner hangs along with the app; on CI the hang
# sampler ends that app instead (.claude/rules/build-tooling.md says what
# else it holds).
ui_test_plan := "-testPlan UI"
# CI's parts run a failed UI test once more, straight after it, in the same
# test runner: a stall gets a second chance, and a real failure fails twice.
# A test whose app hung is retried too, as the hang sampler ends the app and
# the test fails. A test that crashes the test runner, or runs past its time
# allowance, isn't: the runner ends, and a new one goes on from the next
# test. Only a fresh runner would retry those, and xcodebuild retries in one
# by running every test of the part again, which on 2026-12-13 ran all four
# parts past their limits. Local runs don't retry, so a test watched failing
# red-first fails at once.
ui_test_retry := "-retry-tests-on-failure -test-iterations 2"
# A local UI run's result bundle, kept in tmp/ui-results and named for when
# the run started: Xcode prunes its own Logs/Test as the next run starts.
ui_results := "tmp/ui-results/" + datetime("%Y-%m-%d-%H%M%S") + ".xcresult"
testshape := "swift run --quiet --package-path Tools/TestShape testshape"
# Swift files the format, lint and test-shape gates read: tracked, and not
# spike code or vendored sources.
swift_files := `git ls-files '*.swift' | grep -v -E -e '^spikes/' -e '(^|/)ThirdParty/' | tr '\n' ' '`
test_files := `git ls-files '*.swift' | grep -E '/(Tests|UITests)/' | grep -v '^spikes/' | tr '\n' ' '`

# List every recipe
default:
    @just --list

# cloc reads no config file of its own accord.
#
# Count lines of code by language, with the exclusions in .clocrc
cloc:
    cloc --config .clocrc

# gh-stack, GitHub's client for stacked pull requests (MIT), is pinned to
# its release tag: gh installs a compiled extension from a release, never
# a commit. The release isn't immutable, so its files could be replaced
# under the tag, and it runs with the person's gh token, pushing and
# merging: it is trusted as GitHub's own, like gh. No checksum can hold
# it either, as gh signs the file again, ad hoc, as it installs it. The
# age gate counts from when it was first installed here, 2026-12-02. gh
# itself comes from the person's own install
# (.claude/rules/build-tooling.md).
#
# Install the git hooks and gh's stack extension (after `mise install`)
setup:
    lefthook install
    gh extension list | grep -qE 'github/gh-stack[[:space:]]+v0\.3\.0' || { if gh extension list | grep -q 'github/gh-stack'; then gh extension remove stack; fi; gh extension install github/gh-stack --pin v0.3.0; }

# Install Claude Code's plugins for this project and set up code intelligence (once a clone)
agent-setup:
    scripts/agent-setup.sh

# Xcode's plugin moves with each Xcode build, so no path is kept: xcrun
# names this Mac's each time.
#
# Start Claude Code with Xcode's plugin (its MCP tools and skills) loaded
[positional-arguments]
claude *args:
    if plugin="$(xcrun agent plugin path --plugin-format claude)"; then claude --plugin-dir "${plugin}" "$@"; else echo "just claude: this Xcode has no Claude Code plugin; starting without Xcode's tools" >&2; claude "$@"; fi

# Xcode and xcrun xcodeproj refuse the project while what an older branch's
# `just gen` wrote sits beside it, so the recipes that build, open or read
# it remove that first.
[private]
project:
    @scripts/remove-generated-project.sh

# Build the app
build: project
    {{ xcodebuild }} build -quiet

# Build the Debug app and its UI tests, running none: `check` holds the Debug-only code to CI's rule
build-ui-tests: project
    {{ xcodebuild }} build-for-testing -quiet {{ ui_test_plan }}

# A redraw or layout loop keeps the app busy after launch. Needs no
# Automation Mode.
#
# Build the app, open it on a small library, and fail if it stays busy
check-launch: build
    scripts/check-app-settles.sh "{{ app_executable }}"

# Release optimizes across modules, which crashed the compiler where
# Debug built cleanly (0.2.0 and 0.2.1 never shipped), so CI builds both.
# Every build of the scheme is instrumented for coverage, since its tests
# gather it, unless ENABLE_CODE_COVERAGE is off: on the command line, which
# reaches the package's targets too, as release.yml's build does as well.
# The app is then held to what NOTICE says of it, and its SBOM made, as
# release.yml does with the app it ships, the SBOM without a disk image.
#
# Build the app as a release builds it, without its version or update key, check it ships as NOTICE says, and make its SBOM
build-release: project
    xcodebuild -project PracticeKit.xcodeproj -scheme PracticeKit -configuration Release -destination 'generic/platform=macOS' -derivedDataPath tmp/DerivedData.release.noindex ENABLE_CODE_COVERAGE=NO {{ strict }} build -quiet
    scripts/check-release-app.sh tmp/DerivedData.release.noindex/Build/Products/Release/PracticeKit.app tmp/DerivedData.release.noindex/SourcePackages
    scripts/release/make-sbom.sh tmp/DerivedData.release.noindex/Build/Products/Release/PracticeKit.app {{ repository }} > tmp/sbom.spdx.json

# Build and open the app
run: build
    open "{{ derived_data }}/Build/Products/Debug/PracticeKit.app"

# For a person: an agent opens the project with XcodeOpenWorkspace instead
# (CLAUDE.md, Working through Xcode). xed opens the Xcode that xcode-select
# picks, the one mcpbridge talks to.
#
# Open the project in Xcode
xcode: project
    xed PracticeKit.xcodeproj

# Unit tests (the packages and the TestShape tool) and the script tests
test: unit-tests test-scripts test-testshape

# The packages' tests, PracticeKit's and LAME's, as ⌘U runs them: the Unit
# test plan, the scheme's default, with coverage. Built once, so the disk
# images' tests run the same build. Its result bundle says what failed,
# which -quiet leaves out (CI prints it).
[private]
build-unit-tests: project
    {{ xcodebuild }} build-for-testing -quiet -testPlan Unit

# A run past 22 minutes is stuck (CI's takes about ten): the processes, and samples of
# xcodebuild, its service hub and the test processes, go into tmp/hang-samples, which CI
# keeps, and the run is stopped, so the step fails before the job's limit, which would skip
# the steps that keep its result bundle and crash reports (scripts/run-with-deadline.sh).
[private]
unit-tests: build-unit-tests
    mkdir -p tmp
    rm -rf {{ unit_results }}
    scripts/run-with-deadline.sh 1320 tmp/hang-samples {{ xcodebuild }} test-without-building -quiet -testPlan Unit -resultBundlePath {{ unit_results }}

# TestShape's own tests, which no test plan holds (.claude/rules/build-tooling.md)
test-testshape:
    swift test --package-path Tools/TestShape --quiet

# Tests of the gate scripts
test-scripts:
    # With macOS's own bash first, as on CI: Homebrew's newer bash forgives
    # what bash 3.2 does not (an empty array under set -u).
    for test in scripts/*_test.sh scripts/lib/*_test.sh scripts/release/*_test.sh; do PATH="/bin:${PATH}" /bin/bash "${test}"; done

# The listing is the journal's shape, committed so a change of shape shows
# as its diff; JournalShapeTests fails until it is written again. Its
# version's entry in journal.versions.txt beside it is written too: appended
# when Journal.schemaVersion is raised, else rewritten, as the newest follows
# the code until it reaches main (lint-journal-versions keeps main's). Not
# --quiet, which would drop the sentence a version skipped fails with.
#
# Write the journal's shape listing and its version's entry (Tests/JournalTests/Shape/)
journal-shape:
    JOURNAL_SHAPE_WRITE=1 swift test --package-path {{ package }} --filter 'JournalShapeTests/(theCommittedListingIsTheJournalsShape|theRecordOfVersionsEndsAtTheJournalsShape)'

# Seeds a decade's journal once per journal and seed version in
# tmp/journal-timings (minutes), then times each screen's journal reads on a
# fresh clone of it, cold and warm, with the write after them; the table is
# also kept there as latest.md (Sources/Journal/CLAUDE.md, *Writes and
# reads*). Release, as people run it. JOURNAL_TIMINGS_SCREENS=Today,Progress times only the
# screens whose names hold one of those words.
#
# Time each screen's journal reads on a seeded decade
journal-timings:
    mkdir -p tmp/journal-timings
    JOURNAL_TIMINGS="$PWD/tmp/journal-timings" swift test -c release --package-path {{ package }} --filter JournalTimingsTests

# The journal's tests on the iOS 26.5 simulator, whose SwiftData shows
# macOS 27.0.x's defects that this Mac's newer macOS hides
# (Sources/Journal/CLAUDE.md, *What macOS 27.0.x's SwiftData does*). Run
# before pushing a journal change; in neither `check` nor CI, whose unit
# job runs on 27.0.x itself. What the simulator can't pass is listed, with
# why, in scripts/journal-on-ios-simulator.txt.
#
# Run the journal's tests on the iOS 26.5 simulator
journal-on-ios-simulator:
    scripts/journal-on-ios-simulator.sh

# Tests on a real disk image, each made, used and removed in a temporary
# folder, so they run only here, in `check` and in CI's test job, never in
# `test-cover`'s whole run. A save that fails on a really full disk
# closes the journal, and nothing of it is kept
# (Sources/Journal/CLAUDE.md). Copy Mixes To… onto an exFAT disk, which
# can't refuse a taken name as it moves, still copies every mix and
# replaces nothing (Sources/Pipeline/CLAUDE.md). Each suite runs on its
# own, as hdiutil fails some images made at once, from the unit tests'
# build. The test runner passes on what xcodebuild is given with the
# TEST_RUNNER_ prefix, without it.
#
# The tests on disk images
test-disk-images: build-unit-tests
    mkdir -p tmp
    rm -rf tmp/disk-images-*.xcresult
    TEST_RUNNER_DISK_IMAGE_TESTS=1 {{ xcodebuild }} test-without-building -quiet -testPlan Unit -only-testing:JournalTests/FullDiskTests -resultBundlePath tmp/disk-images-full.xcresult
    TEST_RUNNER_DISK_IMAGE_TESTS=1 {{ xcodebuild }} test-without-building -quiet -testPlan Unit -only-testing:PipelineTests/MixesCopyExFATTests -resultBundlePath tmp/disk-images-exfat.xcresult

# Thread Sanitizer instruments every module the plan's targets build, in
# a build of its own beside the unit tests' (Products/Variant-TSan). Which
# tests run is the plan's choice. A report stops the test process, failing
# the run, and is in the test's output in the result bundle, which CI
# prints. CI runs it nightly (.claude/rules/ci-cd.md).
#
# The tests whose code crosses threads, under Thread Sanitizer
test-tsan: project
    mkdir -p tmp
    rm -rf tmp/thread-sanitizer.xcresult
    {{ xcodebuild }} test -quiet -testPlan ThreadSanitizer -resultBundlePath tmp/thread-sanitizer.xcresult

# xcodebuild writes the run's coverage profile anew each run, under
# ProfileData in a folder named for the Mac it ran on.
#
# The packages' unit tests with the coverage floors
test-cover: unit-tests
    scripts/package-coverage.sh {{ derived_data }}/Build/Products/Debug "$(ls -t {{ derived_data }}/Build/ProfileData/*/Coverage.profdata | head -1)" > tmp/package-coverage.json
    scripts/check-coverage.sh tmp/package-coverage.json {{ coverage_min_lines }} {{ coverage_min_regions }}

# UI tests drive the one screen, so a local run waits its turn behind any
# other on this Mac, from any clone or worktree, and runs nothing on a
# locked screen (scripts/with-ui-lock.sh). The build before it doesn't
# wait.
#
# UI tests, including Apple's accessibility audit
test-ui: build-ui-tests
    scripts/with-ui-lock.sh just ui-suite-in-turn

[private]
ui-suite-in-turn:
    scripts/check-app-settles.sh "{{ app_executable }}"
    @mkdir -p tmp/ui-results && echo "UI results: {{ ui_results }}"
    {{ xcodebuild }} test-without-building -quiet {{ ui_test_plan }} -resultBundlePath {{ ui_results }}
    xcrun xccov view --archive --json {{ ui_results }} > tmp/app-coverage.json
    scripts/check-app-coverage.sh {{ app_coverage_min_lines }} tmp/app-coverage.json
    scripts/check-ui-test-leftovers.sh

# PRACTICEKIT_UI_APPEARANCE=light|dark and PRACTICEKIT_UI_ACCENT=graphite|yellow, set for
# the run, show the app in another look than this Mac's, which they leave as it is
# (App/UITests/UITestLook.swift). A run waits its turn as test-ui's does.
# Chosen UI test suites or tests (LearnUITests, LearnUITests/testX), audits included, in the look PRACTICEKIT_UI_APPEARANCE and PRACTICEKIT_UI_ACCENT ask for
test-ui-only +tests: build-ui-tests
    scripts/with-ui-lock.sh just ui-tests-in-turn {{ tests }}

[private]
ui-tests-in-turn +tests:
    scripts/check-app-settles.sh "{{ app_executable }}"
    @mkdir -p tmp/ui-results && echo "UI results: {{ ui_results }}"
    TEST_RUNNER_PRACTICEKIT_UI_APPEARANCE="${PRACTICEKIT_UI_APPEARANCE:-}" TEST_RUNNER_PRACTICEKIT_UI_ACCENT="${PRACTICEKIT_UI_ACCENT:-}" {{ xcodebuild }} test-without-building -quiet {{ ui_test_plan }} -resultBundlePath {{ ui_results }} $(printf -- '-only-testing:PracticeKitUITests/%s ' {{ tests }})

# For a person working in Xcode's window: UI runs on this Mac wait until Return, or 45 minutes
hold-screen:
    scripts/with-ui-lock.sh --hold

# One of several parts of the UI tests, as CI runs them side by side, keeping its coverage,
# and samples of an app a hung test left stuck (tmp/hang-samples). CI, passed on to the
# tests, lets a failed test picture the screen when the app has no window left. A runner
# whose window server freezes stops the part within two minutes, keeping on CI a spindump
# of the window server beside the samples (scripts/run-watching-window-server.sh).
test-ui-shard shard shards: check-launch
    scripts/sample-hung-app.sh "{{ app_executable }}" tmp/hang-samples & watcher=$!; trap 'kill "${watcher}" 2>/dev/null || true' EXIT; only="$(scripts/ui-test-shard.sh {{ shard }} {{ shards }} | sed 's|^|-only-testing:PracticeKitUITests/|')"; TEST_RUNNER_CI="${CI:-}" WINDOW_SERVER_SPINDUMP="${CI:+tmp/hang-samples/window-server-spindump.txt}" scripts/run-watching-window-server.sh {{ xcodebuild }} test -quiet {{ ui_test_plan }} {{ ui_test_retry }} ${only}
    xcrun xccov view --archive --json "$(ls -td {{ derived_data }}/Logs/Test/*.xcresult | head -1)" > tmp/ui-coverage-{{ shard }}.json
    scripts/check-ui-test-leftovers.sh

# The app's coverage across the UI test parts' coverage files in a folder, against its floor
test-ui-coverage folder:
    scripts/check-app-coverage.sh {{ app_coverage_min_lines }} "{{ folder }}"/*.json

# Watch a pull request's CI until a job fails, a new run or attempt starts, or the run ends
watch-pr pr:
    scripts/watch-pr.sh {{ pr }}

# Merge a pull request by rebase once ci-gate passes, if it is current with main and the nightly run allows
merge-when-green pr sha:
    scripts/merge-when-green.sh {{ pr }} {{ sha }}

# Every linter (each lint-* recipe)
lint: lint-format lint-swiftlint lint-testshape lint-testplan lint-targets lint-privacy lint-notice lint-filelength lint-packagesize lint-journal-versions lint-previews lint-shell lint-yaml lint-actions lint-markdown lint-toml lint-typos lint-xcode lint-just

# swift-format, as a check
lint-format:
    swift format lint --strict {{ swift_files }}

# SwiftLint, every warning an error
lint-swiftlint:
    swiftlint lint --strict --quiet

# Every test marks // Arrange, // Act, // Assert
lint-testshape:
    {{ testshape }} {{ test_files }}

# The Unit test plan runs every test target of both packages, whole; ThreadSanitizer some, whole, sanitized
lint-testplan:
    scripts/check-test-plan.sh

# No target of the project sets the version, deployment target or Swift version
lint-targets: project
    scripts/check-target-settings.sh

# No personal detail in a tracked file: a home folder's path, a team, a name
lint-privacy:
    scripts/check-privacy.sh

# Every package, vendored folder and model the app ships is in NOTICE, under an allowed license
lint-notice:
    scripts/check-notice.sh

# Source files under their length ceilings
lint-filelength:
    scripts/check-file-length.sh

# Directories within their file budgets
lint-packagesize:
    scripts/check-package-size.sh

# A journal version on main keeps its entry, but for raw values added.
# Compared with origin/main, or the main JOURNAL_VERSIONS_BASE names, as CI
# sets it (ci.yml).
#
# Each journal version on main keeps its entry (journal.versions.txt)
lint-journal-versions:
    scripts/check-journal-versions.sh

# Every app file that declares a View has a #Preview
lint-previews:
    scripts/check-previews.sh

# Shell formatting and shellcheck
lint-shell:
    shfmt -i 2 -ci -bn -d scripts
    # Every tracked script in any folder under scripts/: git's pathspec * crosses /.
    git ls-files -z 'scripts/*.sh' | xargs -0 shellcheck

# YAML lint
lint-yaml:
    yamllint --strict .

# Workflow lint, security audit and SHA pins
lint-actions:
    actionlint
    zizmor --no-progress .github
    scripts/check-action-pins.sh

# Markdown lint
lint-markdown:
    markdownlint-cli2

# TOML formatting and lint
lint-toml:
    taplo fmt --check
    taplo lint

# Spelling (American English)
lint-typos:
    typos

# The selected Xcode is the one .xcode-version pins
lint-xcode:
    scripts/check-xcode-version.sh

# The justfile is formatted
lint-just:
    just --fmt --check --unstable

# Format everything in place
fmt:
    swift format --in-place {{ swift_files }}
    shfmt -i 2 -ci -bn -w scripts
    markdownlint-cli2 --fix
    taplo fmt
    just --fmt --unstable

# Scan the working tree for secrets
secrets:
    gitleaks dir --redact --no-banner .

# Scan the whole git history for secrets
secrets-history:
    gitleaks git --redact --no-banner

# The full gate CI runs (CI runs the UI tests apart, in parts: test-ui-shard)
check: lint test-cover test-disk-images build-ui-tests test-scripts test-testshape secrets build-release

# Remove build output
clean:
    rm -rf {{ derived_data }} {{ package }}/.build Packages/LAME/.build Tools/TestShape/.build
