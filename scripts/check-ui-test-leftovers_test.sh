#!/usr/bin/env bash
#
# Tests for check-ui-test-leftovers.sh, against folders made here.
#
# Usage:
#   scripts/check-ui-test-leftovers_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly check="${here}/check-ui-test-leftovers.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# leftovers makes a folder holding <count> UI-test libraries and one
# unrelated item, and prints it.
#   leftovers <name> <count>
leftovers() {
  local folder="${workdir}/$1"
  mkdir -p "${folder}/MediaCache"
  local i
  for ((i = 0; i < $2; i++)); do mkdir -p "${folder}/PracticeKitUITests-${i}"; done
  printf '%s\n' "${folder}"
}

few="$(leftovers few 2)"
many="$(leftovers many 9)"
none="$(leftovers none 0)"

expect_exit pass "a few from the last launches" "${check}" "${few}" 5
expect_exit fail "more than the most" "${check}" "${many}" 5
expect_exit pass "none, other files ignored" "${check}" "${none}" 5
expect_output pass "says how many" "2 UI-test leftovers (most 5)" "${check}" "${few}" 5

finish_tests
