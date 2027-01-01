#!/usr/bin/env bash
#
# Merges a pull request by rebase once its ci-gate passes in the newest
# ci.yml run of the commit given, with no check still pending, only while
# it is current with main, and only while main's last finished nightly run
# is green or its red run's cause is fixed.
# ci-gate doesn't check the last two: a green pull request whose run
# predates another's merge broke main once, when both made the same change
# and the rebase stacked them without a conflict.
#
# Usage:
#   scripts/merge-when-green.sh <pull request number> <full head SHA>
#     exits 0 once merged, or when it was merged already; 1 when it won't
#     merge, saying why (the release pull request, or closed without
#     merging, among others)
#
# It never merges the release pull request (release-please's branch, or
# the autorelease: pending label): merging it tags and publishes a
# release, which is the maintainer's to do (CLAUDE.md). Nor any pull
# request of a stack: one into another branch, or the bottom, into main,
# with another open pull request based on it, which would land alone.
#
# A label (ui-tests, full-ci) starts a newer run of the same commit, and an
# older run's green gate still shows until the new one reports, so only
# the newest ci.yml run's gate counts, and an older run's checks are passed
# over. A failed UI part is left to its rerun (rerun-frozen-parts.yml), so
# it isn't a reason to stop; watch-pr.sh reports it. Checks of a cancelled
# run (the duplicate run from opening, or one a push superseded) are passed
# over. A nightly run still going has no verdict yet, so the one before it
# decides. A red nightly run holds the merge until someone finds its root
# cause and the commit on main that fixes it, then names the run in
# NIGHTLY_CAUSE_FIXED=<run id>; a newer red run holds it again.
#
# GitHub allows 5,000 API requests an hour, shared by every gh on the Mac.
# A look asks four questions (two more once it's green) every two and a
# half minutes: about 100 an hour, so several merges and watchers waiting
# at once stay far under the limit.
#
# Seams: GH replaces gh; MERGE_POLL replaces the 150 seconds between
# looks; MERGE_LOOKS replaces the 72 looks (three hours) it makes.
set -euo pipefail

usage() {
  sed -n '/^# Usage:/,/^#$/{/^#$/d;s/^# \{0,1\}//;p;}' "$0" >&2
  exit 2
}

(($# == 2)) || usage
[[ "$1" =~ ^[1-9][0-9]*$ && "$2" =~ ^[0-9a-f]{40}$ ]] || usage
readonly pr="$1" sha="$2"
readonly gh="${GH:-gh}"
readonly poll="${MERGE_POLL:-150}"
readonly looks="${MERGE_LOOKS:-72}"
ci_workflow=""

# commit_runs prints "<run id> <status> <conclusion> <workflow id>" for
# each run of the commit, newest first, with a conclusion of - while it
# runs: one question a look, where asking about each check's run was one a
# check.
commit_runs() {
  "${gh}" run list --commit "${sha}" --limit 50 \
    --json databaseId,status,conclusion,workflowDatabaseId \
    -q '.[] | "\(.databaseId) \(.status) \(.conclusion | if . == "" then "-" else . end) \(.workflowDatabaseId)"'
}

# live_checks prints "<bucket><tab><name>" for each check of the pull
# request that counts: not one of a cancelled run, nor of a ci.yml run
# older than the newest. It reads the runs from ${runs}.
live_checks() {
  local bucket name run conclusion workflow
  while IFS=$'\t' read -r bucket name run; do
    [[ -n "${name}" ]] || continue
    if [[ -n "${run}" ]]; then
      read -r _ _ conclusion workflow <<<"$(awk -v id="${run}" '$1 == id' <<<"${runs}")"
      if [[ "${conclusion}" == cancelled ]] \
        || [[ "${workflow}" == "${ci_workflow}" && "${run}" != "${newest_ci_run}" ]]; then
        continue
      fi
    fi
    printf '%s\t%s\n' "${bucket}" "${name}"
  done < <("${gh}" pr checks "${pr}" --json bucket,name,link \
    -q '.[] | "\(.bucket)\t\(.name)\t\(((.link // "") | capture("/actions/runs/(?<id>[0-9]+)/") | .id) // "")"' \
    || true)
}

# last_nightly prints "<conclusion> <run id>" of main's last finished
# nightly run. One still running has no verdict yet, so the one before it
# decides.
last_nightly() {
  "${gh}" run list --workflow ci.yml --event schedule --branch main \
    --status completed --limit 1 --json conclusion,databaseId \
    -q '.[0] | "\(.conclusion) \(.databaseId)"'
}

# nightly_allows exits 0 when the last nightly run, "<conclusion> <run
# id>", lets a merge go.
nightly_allows() {
  local nightly="$1"
  case "${nightly}" in
    success*) ;;
    *" ${NIGHTLY_CAUSE_FIXED:-none}")
      echo "merge-when-green: the last nightly run is red, its cause fixed on main (${nightly})"
      ;;
    *)
      echo "merge-when-green: the last nightly run on main isn't green (${nightly}); find its root cause and its fix on main, then run again with NIGHTLY_CAUSE_FIXED=<run id>" >&2
      return 1
      ;;
  esac
}

for ((look = 1; look <= looks; look++)); do
  view="$("${gh}" pr view "${pr}" --json state,headRefOid,headRefName,baseRefName,labels \
    -q '"\(.state)\t\(.headRefOid)\t\(.headRefName)\t\(.baseRefName)\t,\([.labels[].name] | join(",")),"' \
    || true)"
  # An empty answer is gh failing for a moment, not the pull request's state.
  if [[ -z "${view}" ]]; then
    sleep "${poll}"
    continue
  fi
  IFS=$'\t' read -r state head branch base labels <<<"${view}"
  case "${state}" in
    OPEN) ;;
    CLOSED)
      echo "merge-when-green: #${pr} was closed without merging" >&2
      exit 1
      ;;
    *)
      echo "merge-when-green: #${pr} is ${state}; nothing to merge"
      exit 0
      ;;
  esac
  if [[ "${branch}" == release-please--* || "${labels}" == *",autorelease: pending,"* ]]; then
    echo "merge-when-green: #${pr} is the release pull request; the maintainer merges it" >&2
    exit 1
  fi
  # A stacked pull request's base is its parent's branch; the stack lands
  # whole, into main, with gh stack merge.
  if [[ "${base}" != main ]]; then
    echo "merge-when-green: #${pr} merges into ${base}, not main; a stack lands with gh stack merge" >&2
    exit 1
  fi
  # A stack's bottom merges into main, and would land without the rest.
  if ! stacked="$("${gh}" pr list --base "${branch}" --state open --json number \
    -q '[.[].number | "#\(.)"] | join(", ")')"; then
    sleep "${poll}"
    continue
  fi
  if [[ -n "${stacked}" ]]; then
    echo "merge-when-green: #${pr} is the base of ${stacked}; a stack lands whole, with gh stack merge" >&2
    exit 1
  fi
  if [[ "${head}" != "${sha}" ]]; then
    echo "merge-when-green: the head moved to ${head}; not merging" >&2
    exit 1
  fi
  if [[ -z "${ci_workflow}" ]]; then
    ci_workflow="$("${gh}" api "repos/{owner}/{repo}/actions/workflows/ci.yml" --jq .id || true)"
  fi
  # shellcheck disable=SC2310 # a failed answer is handled as no answer
  runs="$(commit_runs || true)"
  # No answer is gh failing for a moment, or a commit whose runs haven't
  # started: either way, look again.
  if [[ -z "${ci_workflow}" || -z "${runs}" ]]; then
    sleep "${poll}"
    continue
  fi
  newest_ci_run="$(awk -v ci="${ci_workflow}" '$4 == ci {print $1; exit}' <<<"${runs}")"
  checks="$(live_checks)"
  gate="$(awk -F'\t' '$2 == "ci-gate" {print $1}' <<<"${checks}" | sort -u)"
  failed="$(awk -F'\t' '$1 == "fail" && $2 != "ci-gate" && $2 !~ /^UI tests/ {print $2}' \
    <<<"${checks}" | paste -sd, -)"
  if [[ -n "${failed}" ]]; then
    echo "merge-when-green: failed: ${failed}" >&2
    exit 1
  fi
  pending="$(awk -F'\t' '$1 == "pending"' <<<"${checks}")"
  newest_ci="$(awk -v id="${newest_ci_run}" '$1 == id {print $2, $3}' <<<"${runs}")"
  if [[ "${gate}" == pass && -z "${pending}" && "${newest_ci}" == "completed success" ]]; then
    behind="$("${gh}" api "repos/{owner}/{repo}/compare/main...${sha}" --jq .behind_by || true)"
    # shellcheck disable=SC2310 # a failed answer is handled as no answer
    nightly="$(last_nightly || true)"
    if [[ -z "${behind}" || -z "${nightly}" ]]; then
      sleep "${poll}"
      continue
    fi
    if [[ "${behind}" != 0 ]]; then
      echo "merge-when-green: behind main by ${behind}; rebase on origin/main and push" >&2
      exit 1
    fi
    # shellcheck disable=SC2310 # nightly_allows only returns a status
    nightly_allows "${nightly}" || exit 1
    "${gh}" pr merge "${pr}" --rebase --match-head-commit "${sha}"
    echo "merge-when-green: merged #${pr}"
    exit 0
  fi
  sleep "${poll}"
done
echo "merge-when-green: stopped waiting for ci-gate after ${looks} looks" >&2
exit 1
