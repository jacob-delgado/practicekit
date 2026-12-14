#!/usr/bin/env bash
#
# Tests for ui-test-shard.sh: every UI test class lands in exactly one shard,
# the split balances the seconds measured, or test counts where none are,
# and a bad shard, a bad time, no classes or tests it can't put in a class
# fails.
#
# Usage:
#   scripts/ui-test-shard_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly shard="${here}/ui-test-shard.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# suite writes a UI test class with the given number of tests, of
# XCTestCase or of the base class given.
#   suite <dir> <path> <class> <tests> [base]
suite() {
  local file="$1/App/UITests/$2"
  mkdir -p "$(dirname "${file}")"
  {
    printf 'import XCTest\n\nfinal class %s: %s {\n' "$3" "${5:-XCTestCase}"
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

# based makes a repository holding the suite's own base class, UITestCase,
# which isn't final and holds no tests, and prints where it is.
#   based <name>
based() {
  local dir="${workdir}/$1"
  git init -q "${dir}"
  mkdir -p "${dir}/App/UITests"
  printf 'import XCTest\n\nclass UITestCase: XCTestCase {}\n' \
    >"${dir}/App/UITests/UITestCase.swift"
  printf '%s\n' "${dir}"
}

# expect_dealt wants exactly these classes from the only shard of a
# repository: a class dealt that shouldn't be fails it, as a text found in
# the output wouldn't.
#   expect_dealt <name> <repository> <class>...
expect_dealt() {
  local name="$1" root="$2" got
  shift 2
  count_case
  git -C "${root}" add -A
  if ! got="$(UI_TEST_SHARD_ROOT="${root}" "${shard}" 1 1 2>&1)" \
    || [[ "${got}" != "$(printf '%s\n' "$@")" ]]; then
    fail_case "${name}" "want exactly '$*', got: ${got}"
  fi
}

# expect_refused wants the only shard of a repository refused, saying why.
#   expect_refused <name> <repository> <text>
expect_refused() {
  git -C "$2" add -A
  expect_output fail "$1" "$3" env UI_TEST_SHARD_ROOT="$2" "${shard}" 1 1
}

fixture="$(based base)"
suite "${fixture}" TunerUITests.swift TunerUITests 1 UITestCase
expect_dealt "a class of the suite's base class, not the base" "${fixture}" TunerUITests

fixture="$(based attribute)"
printf '@MainActor final class TunerUITests: UITestCase {\n    func testTunes() {}\n}\n' \
  >"${fixture}/App/UITests/TunerUITests.swift"
expect_dealt "an attribute on the class's line" "${fixture}" TunerUITests

fixture="$(based intermediate)"
printf 'class SessionUITestCase: UITestCase {}\n' >"${fixture}/App/UITests/SessionUITestCase.swift"
suite "${fixture}" TodayUITests.swift TodayUITests 2 SessionUITestCase
expect_dealt "a class of a base between it and UITestCase" "${fixture}" TodayUITests

fixture="$(based helper)"
suite "${fixture}" TunerUITests.swift TunerUITests 1 UITestCase
printf 'private final class Recorder: NSObject {}\n' >>"${fixture}/App/UITests/TunerUITests.swift"
expect_dealt "a suite with a helper class beside it" "${fixture}" TunerUITests

fixture="$(based open)"
printf 'class TunerUITests: UITestCase {\n    func testTunes() {}\n}\n' \
  >"${fixture}/App/UITests/TunerUITests.swift"
expect_refused "a class that isn't final" "${fixture}" \
  "App/UITests/TunerUITests.swift has tests but no final class of a test case"

fixture="$(based two)"
suite "${fixture}" Pair.swift PlayUITests 1 UITestCase
printf 'final class TunerUITests: UITestCase {\n    func testTunes() {}\n}\n' \
  >>"${fixture}/App/UITests/Pair.swift"
expect_refused "two classes in one file" "${fixture}" \
  "App/UITests/Pair.swift declares 2 classes"

fixture="$(based extension)"
suite "${fixture}" TunerUITests.swift TunerUITests 1 UITestCase
printf 'extension TunerUITests {\n    func testMore() {}\n}\n' \
  >"${fixture}/App/UITests/TunerMore.swift"
expect_refused "tests outside a class" "${fixture}" \
  "App/UITests/TunerMore.swift has tests but no final class of a test case"

empty="${workdir}/empty"
git init -q "${empty}"
expect_output fail "no classes" "found no UI test classes" \
  env UI_TEST_SHARD_ROOT="${empty}" "${shard}" 1 1

finish_tests
