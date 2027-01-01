#!/usr/bin/env bash
#
# Tests for push-release-tag.sh. Each case builds a repository with an origin
# and a manifest, makes a head commit, runs the script there with a stand-in for
# gh, and checks whether a tag reached the origin.
#
# Usage:
#   scripts/release/push-release-tag_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/push-release-tag.sh"

# shellcheck source=../lib/testing.sh
source "${here}/../lib/testing.sh"

# The script runs only in GitHub Actions, which sets this; every case but
# the one that leaves it out runs as there.
export GITHUB_ACTIONS=true

# A gh that records what it was asked and answers the questions the script
# puts to it as gh api does: which pull requests a commit came from
# (GH_STUB_PULLS), which releases are published (GH_STUB_RELEASES) and which
# runs release.yml has (GH_STUB_RUNS). Each goes through the script's own --jq
# filter, so the filter is what decides the answer.
mkdir -p "${workdir}/bin"
cat >"${workdir}/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${GH_STUB_LOG}"
if [[ "$1" == "api" ]]; then
  no_runs='{"workflow_runs":[]}'
  case "$*" in
    */releases*) answer="${GH_STUB_RELEASES:-[]}" ;;
    */runs*) answer="${GH_STUB_RUNS:-${no_runs}}" ;;
    *) answer="${GH_STUB_PULLS:-[]}" ;;
  esac
  while (($# > 0)) && [[ "$1" != "--jq" ]]; do
    shift
  done
  jq -r "${2:-.}" <<<"${answer}"
fi
STUB
chmod +x "${workdir}/bin/gh"

# The pulls a commit can come from, as gh api lists them.
readonly released='[{"number":42,"merged_at":"2026-09-20T12:00:00Z","labels":[{"name":"autorelease: pending"}]}]'
readonly unlabeled='[{"number":42,"merged_at":"2026-09-20T12:00:00Z","labels":[{"name":"autorelease: tagged"}]}]'
readonly unmerged='[{"number":42,"merged_at":null,"labels":[{"name":"autorelease: pending"}]}]'
readonly no_pulls='[]'

# quiet_git runs git with the developer's own configuration kept out.
quiet_git() {
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git "$@" >/dev/null 2>&1
}

# repository makes a clone of a fresh origin whose manifest names a version.
#   repository <name> <manifest version>
repository() {
  local name="$1" manifest="$2"
  local origin="${workdir}/${name}.git" clone="${workdir}/${name}"

  quiet_git init --bare --initial-branch=main "${origin}"
  quiet_git init --initial-branch=main "${clone}"
  quiet_git -C "${clone}" config user.name "Test"
  quiet_git -C "${clone}" config user.email "test@example.com"
  quiet_git -C "${clone}" remote add origin "${origin}"
  printf '{\n  ".": "%s"\n}\n' "${manifest}" >"${clone}/.release-please-manifest.json"
  quiet_git -C "${clone}" add .
}

# expect commits a subject, runs the script, and compares what happened.
#   expect <tagged|untagged> <ok|fails> <name> <manifest> <subject> <pulls> [tag]
expect() {
  local want_tag="$1" want_exit="$2" name="$3" manifest="$4" subject="$5" pulls="$6"
  local tag="${7:-v${manifest}}" slug="case${cases}" got_tag="untagged" got_exit="ok"

  count_case
  repository "${slug}" "${manifest}"
  quiet_git -C "${workdir}/${slug}" commit -m "${subject}"
  quiet_git -C "${workdir}/${slug}" push origin main

  if ! (cd "${workdir}/${slug}" \
    && PATH="${workdir}/bin:${PATH}" GH_STUB_LOG="${workdir}/${slug}.log" GH_STUB_PULLS="${pulls}" \
      GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 HEAD_COMMIT_MSG="${subject}" \
      bash "${script}" >"${workdir}/${slug}.out" 2>&1); then
    got_exit="fails"
  fi

  # Asked of git directly: a function in a condition runs with set -e off.
  if git -C "${workdir}/${slug}.git" rev-parse --verify --quiet "refs/tags/${tag}" >/dev/null 2>&1; then
    got_tag="tagged"
  fi

  if [[ "${got_tag}" != "${want_tag}" || "${got_exit}" != "${want_exit}" ]]; then
    fail_case "${name}" "want ${want_tag} and ${want_exit}, got ${got_tag} and ${got_exit}"
    sed 's/^/    /' "${workdir}/${slug}.out" >&2
  fi
}

# decides runs the script's decide step on a message and compares the line it
# wrote to GITHUB_OUTPUT, which the workflow's later steps read.
#   decides <name> <message> <want output>
decides() {
  local name="$1" message="$2" want="$3" output="${workdir}/decide${cases}.out" got

  count_case
  : >"${output}"
  if ! (cd "${workdir}" \
    && GITHUB_OUTPUT="${output}" HEAD_COMMIT_MSG="${message}" bash "${script}" decide >/dev/null 2>&1); then
    fail_case "${name}" "the decide step failed"
    return
  fi

  got="$(<"${output}")"
  if [[ "${got}" != "${want}" ]]; then
    fail_case "${name}" "want '${want}' in GITHUB_OUTPUT, got '${got}'"
  fi
}

expect untagged ok "an ordinary commit" "1.4.0" "feat(jira): add issue transitions" "${no_pulls}"
expect tagged ok "release-please's own release commit" "1.4.0" "chore(main): release 1.4.0" "${released}"
expect tagged ok "a prerelease" "1.4.0-rc.1" "chore(main): release 1.4.0-rc.1" "${released}"

# The subject is one line anybody can write. What it claims has to be what the
# manifest at that commit says, and the commit has to come from a merged pull
# request release-please labeled as a pending release.
expect untagged fails "a version the manifest does not hold" "1.4.0" "chore(main): release 9.9.9" "${released}" "v9.9.9"
expect untagged fails "no pull request holds the commit" "1.4.0" "chore(main): release 1.4.0" "${no_pulls}"
expect untagged fails "a merged pull request not labeled pending" "1.4.0" "chore(main): release 1.4.0" "${unlabeled}"
expect untagged fails "a labeled pull request not merged" "1.4.0" "chore(main): release 1.4.0" "${unmerged}"
expect untagged ok "words after the version" "1.4.0" "chore(main): release 1.4.0 and more" "${released}"
expect untagged ok "a version that is a path" "1.4.0" "chore(main): release 1.4.0/nested" "${released}" "v1.4.0/nested"

# A tag already on the origin can't be moved or deleted. At this release
# commit, it is released unless its release is published or release.yml is
# running for it; at another commit, the version is taken, and the job fails.
#   again <name> <head|earlier> <ok|fails> <dispatched|undispatched> <releases> <runs>
again() {
  local name="$1" where="$2" want_exit="$3" want_dispatch="$4" releases="$5" runs="$6"
  local slug="again${cases}" got_exit=ok got_dispatch=undispatched
  local clone="${workdir}/${slug}"

  count_case
  repository "${slug}" "1.4.0"
  if [[ "${where}" == earlier ]]; then
    quiet_git -C "${clone}" commit -m "fix: an earlier commit"
    quiet_git -C "${clone}" tag v1.4.0
    quiet_git -C "${clone}" commit --allow-empty -m "chore(main): release 1.4.0"
  else
    quiet_git -C "${clone}" commit -m "chore(main): release 1.4.0"
    quiet_git -C "${clone}" tag v1.4.0
  fi
  quiet_git -C "${clone}" push origin main v1.4.0
  quiet_git -C "${clone}" tag -d v1.4.0

  if ! (cd "${clone}" \
    && PATH="${workdir}/bin:${PATH}" GH_STUB_LOG="${clone}.log" GH_STUB_PULLS="${released}" \
      GH_STUB_RELEASES="${releases}" GH_STUB_RUNS="${runs}" \
      GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 HEAD_COMMIT_MSG="chore(main): release 1.4.0" \
      bash "${script}" >"${clone}.out" 2>&1); then
    got_exit=fails
  fi
  if grep -q 'workflow run release.yml --ref v1.4.0' "${clone}.log" 2>/dev/null; then
    got_dispatch=dispatched
  fi
  if [[ "${got_exit}" != "${want_exit}" || "${got_dispatch}" != "${want_dispatch}" ]]; then
    fail_case "${name}" "want ${want_exit} and ${want_dispatch}, got ${got_exit} and ${got_dispatch}"
    sed 's/^/    /' "${clone}.out" >&2
  fi
}

readonly no_releases='[]'
readonly published='[{"tag_name":"v1.3.0"},{"tag_name":"v1.4.0"}]'
readonly no_runs='{"workflow_runs":[]}'
readonly failed_run='{"workflow_runs":[{"status":"completed","conclusion":"failure"}]}'
readonly running='{"workflow_runs":[{"status":"in_progress","conclusion":null}]}'
again "a tag pushed whose dispatch failed" head ok dispatched "${no_releases}" "${no_runs}"
again "a tag whose release run failed" head ok dispatched "${no_releases}" "${failed_run}"
again "a tag whose release is published" head ok undispatched "${published}" "${no_runs}"
again "a tag whose release is running" head ok undispatched "${no_releases}" "${running}"
again "a tag someone pushed on another commit" earlier fails undispatched "${no_releases}" "${no_runs}"
count_case
if ! grep -q "Tag v1.4.0 is taken" "${workdir}/again$((cases - 2)).out"; then
  fail_case "a taken version" "want the job to say the version is taken, got:"
  sed 's/^/    /' "${workdir}/again$((cases - 2)).out" >&2
fi
# gh creates a release with assets as a draft and publishes it once
# they're uploaded, so an upload that failed leaves a draft: unpublished.
readonly draft='[{"tag_name":"v1.3.0","draft":false},{"tag_name":"v1.4.0","draft":true}]'
again "a tag whose release is a draft an upload left" head ok dispatched "${draft}" "${no_runs}"

# A release that goes through dispatches the build and relabels the pull request.
count_case
if ! grep -q 'workflow run release.yml --ref v1.4.0' "${workdir}/case1.log" \
  || ! grep -q 'pr edit 42' "${workdir}/case1.log"; then
  fail_case "a release" "want release.yml dispatched and pull request 42 relabeled, got:"
  sed 's/^/    /' "${workdir}/case1.log" >&2
fi

decides "decide: a release commit" "chore(main): release 1.4.0" "version=v1.4.0"
decides "decide: a prerelease" "chore(main): release 1.4.0-rc.1" "version=v1.4.0-rc.1"
decides "decide: a release subject above a body" $'chore(main): release 1.4.0\n\nnotes' "version=v1.4.0"
decides "decide: an ordinary commit" "fix: x" "version="
decides "decide: words after the version" "chore(main): release 1.4.0 and more" "version="

# A step name the script does not know is refused rather than read as a request
# to tag, even on a commit that would be tagged.
count_case
repository unknown "1.4.0"
quiet_git -C "${workdir}/unknown" commit -m "chore(main): release 1.4.0"
quiet_git -C "${workdir}/unknown" push origin main

if (cd "${workdir}/unknown" \
  && PATH="${workdir}/bin:${PATH}" GH_STUB_LOG="${workdir}/unknown.log" GH_STUB_PULLS="${released}" \
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 HEAD_COMMIT_MSG="chore(main): release 1.4.0" \
    bash "${script}" tag >"${workdir}/unknown.out" 2>&1) \
  || git -C "${workdir}/unknown.git" rev-parse --verify --quiet refs/tags/v1.4.0 >/dev/null 2>&1; then
  fail_case "an unknown step" "want it refused with nothing tagged"
  sed 's/^/    /' "${workdir}/unknown.out" >&2
fi

# Outside GitHub Actions, as a person's or an agent's slip on a Mac, it
# refuses, asking gh nothing and tagging nothing, even on a release commit.
count_case
repository outside "1.4.0"
quiet_git -C "${workdir}/outside" commit -m "chore(main): release 1.4.0"
quiet_git -C "${workdir}/outside" push origin main

if (cd "${workdir}/outside" \
  && env -u GITHUB_ACTIONS PATH="${workdir}/bin:${PATH}" GH_STUB_LOG="${workdir}/outside.log" \
    GH_STUB_PULLS="${released}" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
    HEAD_COMMIT_MSG="chore(main): release 1.4.0" \
    bash "${script}" >"${workdir}/outside.out" 2>&1) \
  || git -C "${workdir}/outside.git" rev-parse --verify --quiet refs/tags/v1.4.0 >/dev/null 2>&1 \
  || [[ -s "${workdir}/outside.log" ]] \
  || ! grep -q "runs only in GitHub Actions" "${workdir}/outside.out"; then
  fail_case "outside GitHub Actions" "want it refused, saying so, with gh asked nothing and nothing tagged"
  sed 's/^/    /' "${workdir}/outside.out" >&2
fi

finish_tests
