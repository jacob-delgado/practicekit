#!/usr/bin/env bash
#
# Tests for check-locked-release.sh, on releases written here as GitHub's
# API gives them, beside the SHA-256 of the assets a run built.
#
# Usage:
#   scripts/release/check-locked-release_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/check-locked-release.sh"

# shellcheck source=../lib/testing.sh
source "${here}/../lib/testing.sh"

readonly dmg_sum=1111111111111111111111111111111111111111111111111111111111111111
readonly zip_sum=2222222222222222222222222222222222222222222222222222222222222222
readonly other_sum=3333333333333333333333333333333333333333333333333333333333333333
readonly sums="${dmg_sum}  PracticeKit-1.2.3.dmg
${zip_sum}  PracticeKit-1.2.3.zip"
readonly good="${workdir}/good.json"

jq -n --arg dmg "sha256:${dmg_sum}" --arg zip "sha256:${zip_sum}" '
  {tag_name: "v1.2.3", immutable: true, assets: [
    {name: "PracticeKit-1.2.3.dmg", digest: $dmg}, {name: "PracticeKit-1.2.3.zip", digest: $zip}]}' \
  >"${good}"

# release writes the good release changed by the jq expression given, as
# the case's name, and prints its path.
#   release <name> <jq-expression>
release() {
  jq "$2" "${good}" >"${workdir}/$1.json"
  echo "${workdir}/$1.json"
}

# check runs the script on a release file with the sums given.
#   check <release> <sums>
check() {
  "${script}" "$2" <"$1"
}

expect_output pass "a locked release with the assets built" "v1.2.3 is locked, with the 2 assets this run built" \
  check "${good}" "${sums}"
expect_exit pass "sums written as sha256sum writes binary files" \
  check "${good}" "${dmg_sum} *PracticeKit-1.2.3.dmg
${zip_sum} *PracticeKit-1.2.3.zip"
expect_output fail "a release that isn't locked" "v1.2.3 is published, but its assets and tag can still change" \
  check "$(release unlocked '.immutable = false')" "${sums}"
expect_output fail "a release that isn't locked says how to lock it" "gh release delete v1.2.3 --yes" \
  check "$(release unlocked-steps '.immutable = false')" "${sums}"
expect_output fail "a release that isn't locked says to read its lock again before deleting it" \
  "re-run this run's check-locked job; only once gh api repos/{owner}/{repo}/releases/tags/v1.2.3 --jq .immutable prints false" \
  check "$(release unlocked-reread '.immutable = false')" "${sums}"
expect_output fail "a release that says nothing of its lock" "can still change" \
  check "$(release no-lock 'del(.immutable)')" "${sums}"
# Made apart from their cases: macOS's bash 3.2 misreads quotes escaped
# inside "$(...)".
changed="$(release changed '.assets[1].digest = "sha256:'"${other_sum}"'"')"
extra="$(release extra '.assets += [{name: "PracticeKit-1.2.3.txt", digest: "sha256:'"${other_sum}"'"}]')"
expect_output fail "an asset other than the one built" \
  "v1.2.3's assets aren't the ones this run built: PracticeKit-1.2.3.zip is ${other_sum}, built as ${zip_sum}" \
  check "${changed}" "${sums}"
expect_output fail "a locked release with another asset says it ships as the next version" \
  "its tag can't move: ship the fix as the next version" check "${changed}" "${sums}"
expect_exit pass "a locked release with another asset isn't published again" \
  test "$(check "${changed}" "${sums}" 2>&1 | grep -c "re-run")" -eq 0
expect_output fail "an asset the run didn't build" "PracticeKit-1.2.3.txt, which this run didn't build" \
  check "${extra}" "${sums}"
expect_output fail "an asset the run built, missing" "PracticeKit-1.2.3.zip isn't one of its assets" \
  check "$(release missing 'del(.assets[1])')" "${sums}"
no_digest="$(release no-digest 'del(.assets[0].digest)')"
expect_output fail "an asset without its digest" "PracticeKit-1.2.3.dmg has no digest" check "${no_digest}" "${sums}"
expect_exit pass "an asset without its digest is said once" \
  test "$(check "${no_digest}" "${sums}" 2>&1 | grep -c "PracticeKit-1.2.3.dmg")" -eq 1
echo "Not Found" >"${workdir}/not-found"
expect_output fail "not a release" "isn't a release jq can read" check "${workdir}/not-found" "${sums}"
expect_output fail "sums that aren't sha256sum's" "a line of the sums isn't a SHA-256 and a name" \
  check "${good}" "${dmg_sum} PracticeKit-1.2.3.dmg"
expect_output 2 "no sums" "Usage:" check "${good}" ""

finish_tests
