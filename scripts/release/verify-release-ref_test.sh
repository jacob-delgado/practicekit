#!/usr/bin/env bash
#
# Tests for verify-release-ref.sh. Each case builds a repository whose main
# holds a release-please release commit tagged for its version, then asks the
# script about one ref.
#
# Usage:
#   scripts/release/verify-release-ref_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/verify-release-ref.sh"

# shellcheck source=../lib/testing.sh
source "${here}/../lib/testing.sh"

repo="${workdir}/repo"
git init -q -b main "${repo}"
git -C "${repo}" config user.email "test@example.invalid"
git -C "${repo}" config user.name "Test"
commit_manifest() { # <version> <subject>
  printf '{ ".": "%s" }\n' "$1" >"${repo}/.release-please-manifest.json"
  git -C "${repo}" add .release-please-manifest.json
  git -C "${repo}" commit -q --allow-empty -m "$2"
}
commit_manifest 0.1.0 "feat: something"
commit_manifest 0.2.0 "chore(main): release 0.2.0 (#12)"
git -C "${repo}" tag v0.2.0
release="$(git -C "${repo}" rev-parse HEAD)"
git -C "${repo}" update-ref refs/remotes/origin/main HEAD
# A release-looking commit that never reached main.
git -C "${repo}" checkout -q -b stray
commit_manifest 0.3.0 "chore(main): release 0.3.0"
git -C "${repo}" tag v0.3.0
stray="$(git -C "${repo}" rev-parse HEAD)"
git -C "${repo}" checkout -q main

verify() { # <tag> <sha> <ref type>
  (cd "${repo}" && TAG="$1" SHA="$2" REF_TYPE="$3" bash "${script}")
}

expect_exit pass "the release commit on main, by its tag" verify v0.2.0 "${release}" tag
expect_exit fail "a run on a branch" verify v0.2.0 "${release}" branch
expect_exit fail "a tag that is not vX.Y.Z" verify release-0.2.0 "${release}" tag
expect_exit fail "a tag pointing elsewhere" verify v0.2.0 "${stray}" tag
expect_exit fail "a release commit off main" verify v0.3.0 "${stray}" tag
expect_exit 2 "no inputs" env -u TAG -u SHA -u REF_TYPE bash "${script}"

finish_tests
