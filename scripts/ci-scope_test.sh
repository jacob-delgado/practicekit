#!/usr/bin/env bash
#
# Tests for ci-scope.sh, against the runs CI starts, described here.
#
# Usage:
#   scripts/ci-scope_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/ci-scope.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

readonly release_branch="release-please--branches--main"

# changing prints the script's decision on one line, for a run whose
# changed files are given, one a line, and whose settings follow
# (EVENT=…, BASE_REF=…, HEAD_REF=…, HEAD_IN_REPO=…, FULL_CI_LABEL=…,
# UI_LABEL=…).
#   changing <files> [NAME=value...]
changing() {
  local files="$1"
  shift
  env -i PATH="${PATH}" "$@" "${script}" <<<"${files}" | paste -sd ' ' -
}

# scope is changing with a Swift file changed.
#   scope [NAME=value...]
scope() {
  changing App/Sources/Today/TodayView.swift "$@"
}

expect_output pass "the nightly run on main" "full=true ui=true nightly=true" scope EVENT=schedule
expect_output pass "a run started by hand" "full=true ui=true nightly=true" scope EVENT=workflow_dispatch
expect_output pass "a push to main" "full=true ui=false nightly=false" scope EVENT=push
expect_output pass "a pull request onto main" "full=true ui=false nightly=false" \
  scope EVENT=pull_request BASE_REF=main HEAD_REF=fix/a HEAD_IN_REPO=true
expect_output pass "one inside a stack" "full=false ui=false nightly=false" \
  scope EVENT=pull_request BASE_REF=fix/a HEAD_REF=fix/b HEAD_IN_REPO=true
expect_output pass "a stack's top, labeled full-ci" "full=true ui=false nightly=false" \
  scope EVENT=pull_request BASE_REF=fix/a HEAD_REF=fix/b HEAD_IN_REPO=true FULL_CI_LABEL=true
expect_output pass "labeled ui-tests" "full=true ui=true nightly=false" \
  scope EVENT=pull_request BASE_REF=main HEAD_REF=fix/a HEAD_IN_REPO=true UI_LABEL=true
expect_output pass "labeled ui-tests, documents alone" "full=true ui=false nightly=false" \
  changing README.md EVENT=pull_request BASE_REF=main HEAD_REF=docs/a HEAD_IN_REPO=true \
  UI_LABEL=true
expect_output pass "labeled ui-tests, its files unlisted" "full=true ui=true nightly=false" \
  changing "" EVENT=pull_request BASE_REF=main HEAD_REF=fix/a HEAD_IN_REPO=true UI_LABEL=true
expect_output pass "the release pull request, unlabeled" "full=true ui=true nightly=false" \
  changing "$(printf '%s\n' CHANGELOG.md .release-please-manifest.json project.yml)" \
  EVENT=pull_request BASE_REF=main HEAD_REF="${release_branch}" HEAD_IN_REPO=true
expect_output pass "its branch's name from a fork" "full=true ui=false nightly=false" \
  scope EVENT=pull_request BASE_REF=main HEAD_REF="${release_branch}" HEAD_IN_REPO=false
expect_output pass "a branch named like it but longer" "full=true ui=false nightly=false" \
  scope EVENT=pull_request BASE_REF=main HEAD_REF="${release_branch}-2" HEAD_IN_REPO=true
expect_output fail "no event refuses" "EVENT is github.event_name" scope
expect_exit 2 "an argument refuses" "${script}" extra

finish_tests
