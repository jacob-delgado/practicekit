#!/usr/bin/env bash
#
# Tests for check-app-coverage.sh, against small xccov reports.
#
# Usage:
#   scripts/check-app-coverage_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly check="${here}/check-app-coverage.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# file prints one file's entry: its path, covered and executable lines.
file() {
  printf '{"path":"%s","coveredLines":%d,"executableLines":%d}' "$1" "$2" "$3"
}

# report writes a report with the app target holding the given files.
#   report <name> <file>...
report() {
  local path="${workdir}/$1.json"
  shift
  local IFS=,
  printf '{"targets":[{"name":"PracticeKit.app","files":[%s]},{"name":"PracticeKitUITests.xctest","files":[%s]}]}\n' \
    "$*" "$(file /r/App/UITests/T.swift 0 100)" >"${path}"
  printf '%s\n' "${path}"
}

app_9_of_10="$(file /r/App/Sources/Player/PlayerModel.swift 9 10)"
hook_0_of_90="$(file /r/App/Sources/Testing/UITestLibrary.swift 0 90)"
package_0_of_90="$(file /r/Packages/PracticeKit/Sources/Audio/A.swift 0 90)"

ninety="$(report ninety "${app_9_of_10}" "${hook_0_of_90}" "${package_0_of_90}")"
no_app="$(report no-app "${hook_0_of_90}")"

expect_exit pass "at the floor, ignoring hooks, the package and the tests" "${check}" "${ninety}" 90
expect_exit fail "under the floor" "${check}" "${ninety}" 91
expect_output pass "prints the coverage" "lines 90.0% (floor 90)" "${check}" "${ninety}" 90
expect_exit fail "a report with no app files" "${check}" "${no_app}" 0
expect_exit fail "a floor that is not a number" "${check}" "${ninety}" ninety
expect_exit fail "a missing report" "${check}" "${workdir}/missing.json" 90

finish_tests
