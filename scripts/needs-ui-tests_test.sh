#!/usr/bin/env bash
#
# Tests for needs-ui-tests.sh, against lists of changed files made here.
#
# Usage:
#   scripts/needs-ui-tests_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/needs-ui-tests.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# changed runs the script on the paths given, one a line, as CI lists a pull
# request's files.
#   changed [path...]
changed() {
  if (($# == 0)); then
    "${script}" </dev/null
  else
    printf '%s\n' "$@" | "${script}"
  fi
}

expect_output pass "only documents" "false" \
  changed README.md docs/design.md App/CLAUDE.md "docs/a note.md"
expect_output pass "a generated document beside them" "false" \
  changed docs/modes.json docs/modes.md
expect_output pass "Swift among the documents" "true" \
  changed README.md App/Sources/Today/TodayView.swift
expect_output pass "a recipe" "true" changed justfile
expect_output pass "the workflow itself" "true" changed .github/workflows/ci.yml
expect_output pass "a name that only contains .md" "true" changed App/notes.md.swift
expect_output pass "a path git quoted for its newline" "true" \
  changed '"docs/odd\nname.md"'
expect_output pass "nothing listed runs them" "true" changed
expect_output pass "and says why" "no changed files listed" changed

finish_tests
