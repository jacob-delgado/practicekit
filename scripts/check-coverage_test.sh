#!/usr/bin/env bash
#
# Tests for check-coverage.sh, against hand-written llvm-cov reports.
#
# Usage:
#   scripts/check-coverage_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly check="${here}/check-coverage.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# file_entry prints one file's JSON with its line and region counts.
#   file_entry <path> <lines-covered> <lines> <regions-covered> <regions>
file_entry() {
  printf '{"filename":"%s","summary":{"lines":{"covered":%d,"count":%d},"regions":{"covered":%d,"count":%d}}}' \
    "$1" "$2" "$3" "$4" "$5"
}

# report writes a report of the given file entries and prints its path.
#   report <name> <entry>...
report() {
  local path="${workdir}/$1.json"
  shift
  local IFS=,
  printf '{"data":[{"files":[%s]}]}\n' "$*" >"${path}"
  printf '%s\n' "${path}"
}

source_9_of_10="$(file_entry /r/Sources/Library/A.swift 9 10 9 10)"
test_0_of_50="$(file_entry /r/Tests/LibraryTests/ATests.swift 0 50 0 50)"
dependency_0_of_50="$(file_entry /r/.build/checkouts/x/Sources/X/Other.swift 0 50 0 50)"
xcode_dependency_0_of_50="$(file_entry /d/SourcePackages/checkouts/x/Sources/X/Other.swift 0 50 0 50)"

ninety="$(report ninety "${source_9_of_10}" "${test_0_of_50}" "${dependency_0_of_50}")"
expect_exit pass "at the floor, ignoring tests and dependencies" "${check}" "${ninety}" 90 90
expect_exit fail "under the line floor" "${check}" "${ninety}" 91 90
expect_exit fail "under the region floor" "${check}" "${ninety}" 90 91
expect_output pass "prints the ratchet targets" "ratchet targets: lines 88, regions 88" \
  "${check}" "${ninety}" 0 0

xcode="$(report xcode "${source_9_of_10}" "${xcode_dependency_0_of_50}")"
expect_exit pass "ignoring a dependency xcodebuild checked out" "${check}" "${xcode}" 90 90

two_files="$(report two "${source_9_of_10}" "$(file_entry /r/Sources/B/B.swift 1 10 5 10)")"
expect_exit fail "sums across Sources files" "${check}" "${two_files}" 60 0

no_sources="$(report none "${test_0_of_50}")"
expect_exit fail "a report with no Sources files" "${check}" "${no_sources}" 0 0
expect_exit fail "a floor that is not a number" "${check}" "${ninety}" ninety 90
expect_exit fail "a floor over 100" "${check}" "${ninety}" 101 90
expect_exit fail "a missing report" "${check}" "${workdir}/missing.json" 90 90

finish_tests
