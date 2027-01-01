#!/usr/bin/env bash
#
# Tests for check-codeql-extraction.sh, with SARIF files made here as
# CodeQL writes them: a scan that extracted the package, one that
# extracted next to nothing, one whose count is missing, no file at all,
# and a floor that isn't a number.
#
# Usage:
#   scripts/check-codeql-extraction_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly check="${here}/check-codeql-extraction.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# sarif <file> <nodes> writes a SARIF file whose run counts the AST nodes
# given, beside the unresolved ones, as CodeQL's metric queries do; a
# count of "none" leaves the extracted nodes' metric out.
sarif() {
  local file="$1" nodes="$2"
  jq -n --arg nodes "${nodes}" '{runs: [{tool: {driver: {name: "CodeQL"}},
    properties: {metricResults: ([
      {ruleId: "swift/diagnostics/unresolved-ast-nodes", value: 18459}]
      + (if $nodes == "none" then []
         else [{ruleId: "swift/diagnostics/ast-nodes", value: ($nodes | tonumber)}] end))}}]}' \
    >"${file}"
}

sarif "${workdir}/extracted.sarif" 883512
expect_output pass "a scan that extracted the package passes" \
  "extracted 883512 AST nodes" "${check}" "${workdir}/extracted.sarif" 440000

sarif "${workdir}/nothing.sarif" 212
expect_output 1 "a scan that extracted next to nothing fails, saying so" \
  "extracted 212 AST nodes, fewer than 440000" \
  "${check}" "${workdir}/nothing.sarif" 440000

sarif "${workdir}/uncounted.sarif" none
expect_output 1 "a scan whose count is missing fails: it measured nothing" \
  "holds no count of extracted AST nodes" \
  "${check}" "${workdir}/uncounted.sarif" 440000

expect_output 1 "no SARIF file fails" "no SARIF file at" \
  "${check}" "${workdir}/missing.sarif" 440000

expect_output 2 "a floor that isn't a number prints the usage" "Usage:" \
  "${check}" "${workdir}/extracted.sarif" lots
expect_output 2 "no arguments print the usage" "Usage:" "${check}"

finish_tests
