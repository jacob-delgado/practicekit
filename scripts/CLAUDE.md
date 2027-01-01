# scripts

How to write, change and test a gate script or a data file a gate reads. The
root `CLAUDE.md` still applies. What each gate enforces is in its own header.
Most gates are ported from jacob-delgado/workflow and sound-barrier/recall;
keep them recognizably the same so a fix can travel between the repos.

## Shell style

The [Google Shell Style Guide](https://google.github.io/styleguide/shellguide.html):
`shfmt -i 2 -ci -bn` formatting, shellcheck-clean against `.shellcheckrc`
(every optional check but SC2312), `set -euo pipefail`, `readonly` for
constants, a usage block in the header that `usage()` prints. lefthook formats
and checks a staged script on commit.

## Every script has a sibling test

`<name>.sh` comes with `<name>_test.sh` in the same commit, and a change to a
script changes or adds a case in its test. `just test-scripts` runs every
`*_test.sh`.

- **The harness is `lib/testing.sh`**, sourced after the test's own
  `set -euo pipefail`: a work directory removed on exit (`${workdir}`), git's
  repository variables cleared, and `expect_exit <want> <name> <command>...` /
  `expect_output <want> <name> <text> <command>...`, where `<want>` is `pass`,
  `fail` or an exact status. `run_in <dir>` runs a command from a directory;
  `finish_tests` ends the run.
- **A gate's seams are its environment**: it reads this repository unless a
  variable points it at a fixture (`PACKAGE_SIZE_ROOT`, `ACTION_PINS_ROOT`,
  `XCODE_VERSION_ROOT`, `XCODEBUILD`).
- **Red first**: add the case, watch `bash scripts/<name>_test.sh` fail, then
  change the script. A refusal's case holds the words it prints
  (`expect_output`), so a gate failing for the wrong reason fails the test.
- **A case waits on what the script says or does, never a fixed sleep**,
  and a script's poll is a seam its test sets to zero or a tenth of a
  second (`UI_LOCK_POLL`, `WATCH_PR_POLL`, `MERGE_POLL`). Sleeps helped
  push CI's unit job past its 40-minute limit, and on a busy Mac a sleep
  can end before the script has looked at all.

## What the gates hold to

- **Files git sees, never `find`** (`git ls-files`): those committed or
  staged. `check-package-size.sh` counts the working tree as `git add -A`
  would commit it, so a new file counts before it is staged; a scratch
  file stays out of it only in an ignored place such as `tmp/`. Its
  pre-push run (`--committed`) counts the commit checked out, what the
  push sends. **A gate refuses to pass having measured nothing.**
- **A gate that reads a build product** takes the product as an
  argument, its seam, and runs in, or right after, the recipe that builds
  it: `check-app-settles.sh` in `just check-launch`, after its `build`;
  `check-release-app.sh` in `just build-release`, after the build. To look
  through the product it uses `find`, since git tracks none of a build's
  files and what the build wrote is what ships. Its test makes a small
  product of its own: app bundles around bash stand-ins for the launch
  gate, binaries built with `xcrun clang` for the release gate.
- **A threshold that is not a number fails the gate**, never silently passes.

## Data files

- `package-size-budgets.txt`: every entry has its WHY on the lines directly
  above it. A change to a number appends a row to
  `package-size-budget-history.md`; earlier rows are never rewritten.
- `journal-on-ios-simulator.txt`: what the journal's tests can't do on
  the iOS 26.5 simulator, every entry with its reason in a comment
  directly above it, or above the entries it follows. A listed test that
  passes there fails the run, so an entry goes once the simulator passes
  it.
