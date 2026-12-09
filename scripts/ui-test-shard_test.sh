#!/usr/bin/env bash
#
# Tests for ui-test-shard.sh: every UI test class lands in exactly one shard,
# the split balances the seconds measured, or test counts where none are,
# and a bad shard, a bad time or no classes fails.
#
# Usage:
#   scripts/ui-test-shard_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly shard="${here}/ui-test-shard.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# suite writes a UI test class with the given number of tests.
#   suite <dir> <path> <class> <tests>
suite() {
  local file="$1/App/UITests/$2"
  mkdir -p "$(dirname "${file}")"
  {
    printf 'import XCTest\n\nfinal class %s: XCTestCase {\n' "$3"
    for ((i = 0; i < $4; i++)); do
      printf '    func testCase%d() {}\n' "${i}"
    done
    printf '}\n'
  } >"${file}"
}

# repository makes a repository of four suites (5, 3, 2 and 1 tests, one in
# a folder) and prints where it is.
repository() {
  local dir="${workdir}/repo"
  git init -q "${dir}"
  suite "${dir}" PlayUITests.swift PlayUITests 5
  suite "${dir}" TunerUITests.swift TunerUITests 3
  suite "${dir}" Player/LoopUITests.swift LoopUITests 2
  suite "${dir}" NotesUITests.swift NotesUITests 1
  printf 'enum Helper {}\n' >"${dir}/App/UITests/Helper.swift"
  git -C "${dir}" add -A
  printf '%s\n' "${dir}"
}

repo="$(repository)"
readonly repo

# split runs the script against the fixture repository.
#   split <shard> <shards>
split() {
  UI_TEST_SHARD_ROOT="${repo}" "${shard}" "$@"
}

# The largest first, each to the shard with the fewest tests so far: Play
# to 1, Tuner to 2, Loop to 2 (3 < 5), Notes to 1 (a tie goes to the first).
expect_output pass "the first shard" "NotesUITests
PlayUITests" split 1 2
expect_output pass "the second shard" "LoopUITests
TunerUITests" split 2 2

count_case
together="$(
  split 1 3
  split 2 3
  split 3 3
)"
if [[ "$(sort <<<"${together}")" != "$(printf '%s\n' LoopUITests NotesUITests PlayUITests TunerUITests)" ]]; then
  fail_case "every class once" "got: ${together}"
fi

expect_output pass "one shard runs everything" "LoopUITests
NotesUITests
PlayUITests
TunerUITests" split 1 1
expect_output fail "a shard past the last" "shard 3 of 2" split 3 2
expect_output fail "shard zero" "shard 0 of 2" split 0 2
expect_output fail "not a number" "shard and shards must be whole numbers" split one 2
expect_output fail "no arguments" "scripts/ui-test-shard.sh <shard> <shards>" "${shard}"

# seconds writes the fixture's measured times, one "<seconds> <class>" line
# each, under a comment.
#   seconds <line>...
seconds() {
  mkdir -p "${repo}/scripts"
  printf '# Measured on CI.\n\n' >"${repo}/scripts/ui-test-seconds.txt"
  printf '%s\n' "$@" >>"${repo}/scripts/ui-test-seconds.txt"
}

# Measured, the largest first: Notes (100) to 1, Tuner (30), Loop (20) and
# Play (10) to 2, though Play has the most tests.
seconds "100 NotesUITests" "10 PlayUITests" "30 TunerUITests" "20 LoopUITests"
expect_output pass "by the seconds measured" "NotesUITests" split 1 2
expect_output pass "the rest by seconds" "LoopUITests
PlayUITests
TunerUITests" split 2 2

# A class not measured weighs its tests at the measured classes' seconds a
# test: 80 seconds over 6 tests, so Tuner 40 and Loop 27. Play (50) to 1,
# Tuner to 2, Notes (30) to 2, Loop to 1.
seconds "30 NotesUITests" "50 PlayUITests" "70 GoneUITests"
expect_output pass "a class not measured, by its tests" "LoopUITests
PlayUITests" split 1 2

seconds "about-a-minute TunerUITests"
expect_output fail "a time that isn't a number" \
  "ui-test-seconds.txt: 'about-a-minute TunerUITests' is not '<seconds> <class>'" split 1 2
rm "${repo}/scripts/ui-test-seconds.txt"

empty="${workdir}/empty"
git init -q "${empty}"
expect_output fail "no classes" "found no UI test classes" \
  env UI_TEST_SHARD_ROOT="${empty}" "${shard}" 1 1

finish_tests
