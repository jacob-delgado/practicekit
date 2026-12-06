#!/usr/bin/env bash
#
# Tests for check-app-coverage.sh, against small xccov line archives.
#
# Usage:
#   scripts/check-app-coverage_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly check="${here}/check-app-coverage.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# lines prints one file's lines: ten executable lines, those listed having
# run, and a comment line that is not executable.
#   lines <path> [ran-line...]
lines() {
  local path="$1" entries="" line
  shift
  for line in 1 2 3 4 5 6 7 8 9 10; do
    if [[ " $* " == *" ${line} "* ]]; then
      entries+="{\"line\":${line},\"isExecutable\":true,\"executionCount\":2},"
    else
      entries+="{\"line\":${line},\"isExecutable\":true,\"executionCount\":0},"
    fi
  done
  printf '"%s":[%s{"line":11,"isExecutable":false}]' "${path}" "${entries}"
}

# archive writes a run's archive of the given files' lines.
#   archive <name> <lines>...
archive() {
  local path="${workdir}/$1.json"
  shift
  local IFS=,
  printf '{%s}\n' "$*" >"${path}"
  printf '%s\n' "${path}"
}

readonly model=/r/App/Sources/Player/PlayerModel.swift
hooks="$(lines /r/App/Sources/Testing/UITestLibrary.swift)"
package="$(lines /r/Packages/PracticeKit/Sources/Audio/A.swift)"
tests="$(lines /r/App/UITests/T.swift)"

ninety="$(archive ninety "$(lines "${model}" 1 2 3 4 5 6 7 8 9)" "${hooks}" "${package}" "${tests}")"
first_half="$(archive first-half "$(lines "${model}" 1 2 3 4 5)")"
second_half="$(archive second-half "$(lines "${model}" 5 6 7 8 9)")"
no_app="$(archive no-app "${hooks}")"
printf '{}\n' >"${workdir}/empty.json"
printf 'not json\n' >"${workdir}/broken.json"

expect_exit pass "at the floor, ignoring hooks, the package and the tests" "${check}" 90 "${ninety}"
expect_exit fail "under the floor" "${check}" 91 "${ninety}"
expect_output pass "prints the coverage" "lines 90.0% (floor 90)" "${check}" 90 "${ninety}"
expect_exit fail "one part of a split run alone" "${check}" 90 "${first_half}"
expect_output pass "a line any run ran counts once" "lines 90.0% (floor 90)" \
  "${check}" 90 "${first_half}" "${second_half}"
expect_output fail "no app files" "no App/Sources lines" "${check}" 0 "${no_app}"
expect_output fail "an empty archive" "no App/Sources lines" "${check}" 0 "${workdir}/empty.json"
expect_output fail "not an archive" "cannot read" "${check}" 0 "${workdir}/broken.json"
expect_exit fail "a floor that is not a number" "${check}" ninety "${ninety}"
expect_output fail "a missing archive" "no coverage file" "${check}" 90 "${workdir}/missing.json"
expect_output fail "no archives" "Usage" "${check}" 90

finish_tests
