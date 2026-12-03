#!/usr/bin/env bash
#
# Tests for check-file-length.sh: the gate must measure real files, and must
# never report success when it measured nothing.
#
# Usage:
#   scripts/check-file-length_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly check="${here}/check-file-length.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# expect runs the gate in a directory and compares its exit to pass or fail.
#   expect <pass|fail> <name> <dir>
expect() {
  expect_exit "$1" "$2" run_in "$3" "${check}"
}

# lines writes a file of the given number of lines.
#   lines <count>
lines() {
  awk -v count="$1" 'BEGIN { for (i = 0; i < count; i++) print "x" }'
}

# repository_with makes a repository tracking a short Swift file and a file of
# the given length at path, and prints where it is.
#   repository_with <name> <path> <lines>
repository_with() {
  local dir="${workdir}/$1"
  mkdir -p "$(dirname "${dir}/$2")"
  git -C "${dir}" init -q
  printf 'let x = 1\n' >"${dir}/Small.swift"
  lines "$3" >"${dir}/$2"
  git -C "${dir}" add Small.swift "$2"
  printf '%s\n' "${dir}"
}

# A directory that is not a git repository: git cannot list its files, and the
# gate must refuse rather than pass on nothing measured.
notrepo="${workdir}/notrepo"
mkdir -p "${notrepo}"
lines 901 >"${notrepo}/Big.swift"
expect fail "a directory that is not a repository" "${notrepo}"

# A repository that tracks nothing the gate measures must not pass either.
empty="${workdir}/empty"
mkdir -p "${empty}"
git -C "${empty}" init -q
printf '# notes\n' >"${empty}/README.md"
git -C "${empty}" add README.md
expect fail "a repository with nothing to measure" "${empty}"

expect pass "a repository within the ceiling" "$(repository_with short Other.swift 10)"
expect fail "a Swift file past the hard ceiling" "$(repository_with long Big.swift 801)"
expect pass "a file past the soft target but within the ceiling" \
  "$(repository_with soft Medium.swift 600)"

# The other measured languages fail the same way.
for path in tool.sh Shim.cpp shim.c shim.h; do
  expect fail "an over-length ${path}" "$(repository_with "lang-${path}" "${path}" 801)"
done

# Vendored trees are exempt; a hand-written file beside them is not.
expect pass "an over-length vendored header in a spike" \
  "$(repository_with vendored spikes/x/Vendor/lib/big.h 2000)"
expect pass "an over-length file under ThirdParty" \
  "$(repository_with thirdparty ThirdParty/lame/big.c 2000)"
expect pass "an over-length file under a nested ThirdParty" \
  "$(repository_with nested-thirdparty Packages/P/ThirdParty/lib/big.h 2000)"
expect fail "an over-length hand-written file in a spike" \
  "$(repository_with spike-code spikes/x/Sources/Big.swift 801)"

# A test file is held to a lower ceiling than source, 700 lines.
for path in Packages/PracticeKit/Tests/LibraryTests/BigTests.swift App/UITests/BigUITests.swift \
  scripts/big_test.sh; do
  expect fail "a test file past the test ceiling: ${path}" \
    "$(repository_with "test-${path//\//-}" "${path}" 701)"
done
expect pass "a test file at the test ceiling" \
  "$(repository_with at-test-ceiling Packages/P/Tests/T/AtTests.swift 700)"
expect pass "a source file past the test ceiling" "$(repository_with source-past Big.swift 701)"

# --list marks a test file past its ceiling as over, and the same length in
# source only as soft.
listed="$(repository_with listed Tests/BigTests.swift 701)"
lines 701 >"${listed}/Big.swift"
git -C "${listed}" add Big.swift
expect_output pass "--list marks a test file past its ceiling" "  701  Tests/BigTests.swift  <= OVER" \
  run_in "${listed}" "${check}" --list
expect_output pass "--list marks a source file the same length soft" "  701  Big.swift  <= soft" \
  run_in "${listed}" "${check}" --list

finish_tests
