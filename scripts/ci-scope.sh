#!/usr/bin/env bash
#
# Says which macOS jobs a CI run holds, for ci.yml's Scope job: prints
# `full=true|false` (lint and the unit tests), `ui=true|false` (the UI
# suite) and `nightly=true|false` (the Thread Sanitizer run), one a line,
# as $GITHUB_OUTPUT takes them.
#
# full: every run but a pull request's; of those, one onto main (a stack's
#   bottom) and one labeled full-ci (its top, which holds every commit).
#   The pull requests between run only the Linux checks.
# ui: main nightly, and a run started by hand; a pull request labeled
#   ui-tests, and release-please's pull request as if it were (its branch
#   release-please--branches--main, in this repository, not a fork's of
#   that name), as its run is the app's last check before a release:
#   either unless every file it changes is a document (needs-ui-tests.sh).
#   Never a push.
# nightly: main nightly, and a run started by hand, which runs the UI suite
#   too (`just test-tsan` runs the plan alone, here).
#
# Usage:
#   scripts/ci-scope.sh <<<"$(git diff --name-only --no-renames HEAD^1 HEAD)"
#     reads a pull request's changed files, one a line, from standard
#     input (none listed runs the UI suite where it is asked for), and the
#     run from the environment:
#       EVENT          github.event_name
#       BASE_REF       a pull request's base branch
#       HEAD_REF       a pull request's own branch
#       HEAD_IN_REPO   true when that branch is in this repository, not a fork
#       FULL_CI_LABEL  true when it is labeled full-ci
#       UI_LABEL       true when it is labeled ui-tests
set -euo pipefail

readonly release_branch="release-please--branches--main"

usage() {
  sed -n '/^# Usage:/,/^set /{/^set /d;s/^# \{0,1\}//;p;}' "$0"
}

if (($# > 0)); then
  usage >&2
  exit 2
fi

event="${EVENT:?EVENT is github.event_name}"
full=true
ui=false
nightly=false
case "${event}" in
  schedule | workflow_dispatch)
    ui=true
    nightly=true
    ;;
  pull_request)
    if [[ "${BASE_REF:-}" != main && "${FULL_CI_LABEL:-}" != true ]]; then
      full=false
    fi
    if [[ "${UI_LABEL:-}" == true ]] \
      || [[ "${HEAD_REF:-}" == "${release_branch}" && "${HEAD_IN_REPO:-}" == true ]]; then
      ui="$("$(dirname "$0")/needs-ui-tests.sh")"
    fi
    ;;
  *) ;;
esac
echo "full=${full}"
echo "ui=${ui}"
echo "nightly=${nightly}"
