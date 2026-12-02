#!/usr/bin/env bash
#
# Tests for check-action-pins.sh.
#
# Usage:
#   scripts/check-action-pins_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly check="${here}/check-action-pins.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

readonly sha="3d3c42e5aac5ba805825da76410c181273ba90b1"

# workflow_with writes a workflow holding one `uses:` line and prints its root.
#   workflow_with <name> <uses-value>
workflow_with() {
  local dir="${workdir}/$1"
  mkdir -p "${dir}/.github/workflows"
  printf 'jobs:\n  x:\n    steps:\n      - uses: %s\n' "$2" >"${dir}/.github/workflows/ci.yml"
  printf '%s\n' "${dir}"
}

# expect runs the gate against a root.
#   expect <pass|fail> <name> <root>
expect() {
  expect_exit "$1" "$2" env ACTION_PINS_ROOT="$3" "${check}"
}

expect pass "a SHA pin with its version" "$(workflow_with ok "actions/checkout@${sha} # v7.0.1")"
expect pass "a sub-path action" "$(workflow_with sub "github/codeql-action/init@${sha} # v4.38.3")"
expect pass "a local action" "$(workflow_with local "./.github/actions/setup")"
expect fail "a tag pin" "$(workflow_with tag "actions/checkout@v7")"
expect fail "a SHA pin without its version" "$(workflow_with bare "actions/checkout@${sha}")"
expect fail "a short SHA" "$(workflow_with short "actions/checkout@3d3c42e # v7.0.1")"
expect fail "a branch" "$(workflow_with branch "actions/checkout@main # v7")"

composite="$(workflow_with composite "actions/checkout@${sha} # v7.0.1")"
mkdir -p "${composite}/.github/actions/setup"
printf 'runs:\n  steps:\n    - uses: jdx/mise-action@v5\n' >"${composite}/.github/actions/setup/action.yml"
expect fail "a tag pin inside a local composite action" "${composite}"

nogithub="${workdir}/nogithub"
mkdir -p "${nogithub}"
expect fail "a repository without .github" "${nogithub}"

finish_tests
