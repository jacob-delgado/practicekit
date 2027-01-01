#!/usr/bin/env bash
#
# Merges a pull request by rebase the moment its ci-gate passes, only at
# the commit given, only while it is current with main, and only while
# main's last finished nightly run is green or its red run's cause is
# fixed.
# ci-gate doesn't check the last two: a green pull request whose run
# predates another's merge broke main once, when both made the same change
# and the rebase stacked them without a conflict.
#
# Usage:
#   scripts/merge-when-green.sh <pull request number> <full head SHA>
#     exits 0 once merged, or when it was merged already; 1 when it won't
#     merge, saying why (closed without merging, among others)
#
# A failed UI part is left to its rerun (rerun-frozen-parts.yml), so it
# isn't a reason to stop; watch-pr.sh reports it. Checks of a cancelled run
# (the duplicate run from opening, or one a push superseded) are passed
# over. A nightly run still going has no verdict yet, so the one before it
# decides. A red nightly run holds the merge until someone finds its root
# cause and the commit on main that fixes it, then names the run in
# NIGHTLY_CAUSE_FIXED=<run id>; a newer red run holds it again.
#
# Seams: GH replaces gh; MERGE_POLL replaces the 30 seconds between looks;
# MERGE_LOOKS replaces the 360 looks (three hours) it makes.
set -euo pipefail

usage() {
  sed -n '/^# Usage:/,/^#$/{/^#$/d;s/^# \{0,1\}//;p;}' "$0" >&2
  exit 2
}

(($# == 2)) || usage
[[ "$1" =~ ^[1-9][0-9]*$ && "$2" =~ ^[0-9a-f]{40}$ ]] || usage
readonly pr="$1" sha="$2"
readonly gh="${GH:-gh}"
readonly poll="${MERGE_POLL:-30}"
readonly looks="${MERGE_LOOKS:-360}"

# live_checks prints "<bucket><tab><name>" for each check of the pull
# request, passing over those of cancelled runs.
live_checks() {
  local bucket name link run
  while IFS=$'\t' read -r bucket name link; do
    [[ -n "${name}" ]] || continue
    run="$(sed -n 's#.*/actions/runs/\([0-9]*\)/.*#\1#p' <<<"${link}")"
    if [[ -n "${run}" ]] \
      && [[ "$("${gh}" run view "${run}" --json conclusion -q .conclusion)" == cancelled ]]; then
      continue
    fi
    printf '%s\t%s\n' "${bucket}" "${name}"
  done < <("${gh}" pr checks "${pr}" --json bucket,name,link \
    -q '.[] | "\(.bucket)\t\(.name)\t\(.link)"' || true)
}

# nightly_allows exits 0 when main's last finished nightly run lets a merge
# go. One still running has no verdict yet, so the one before it decides.
nightly_allows() {
  local nightly
  nightly="$("${gh}" run list --workflow ci.yml --event schedule --branch main \
    --status completed --limit 1 --json conclusion,databaseId \
    -q '.[0] | "\(.conclusion) \(.databaseId)"')"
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
  state="$("${gh}" pr view "${pr}" --json state -q .state || true)"
  # An empty answer is gh failing for a moment, not the pull request's state.
  if [[ -z "${state}" ]]; then
    sleep "${poll}"
    continue
  fi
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
  head="$("${gh}" pr view "${pr}" --json headRefOid -q .headRefOid)"
  if [[ "${head}" != "${sha}" ]]; then
    echo "merge-when-green: the head moved to ${head}; not merging" >&2
    exit 1
  fi
  checks="$(live_checks)"
  gate="$(awk -F'\t' '$2 == "ci-gate" {print $1}' <<<"${checks}" | sort -u)"
  failed="$(awk -F'\t' '$1 == "fail" && $2 != "ci-gate" && $2 !~ /^UI tests/ {print $2}' \
    <<<"${checks}" | paste -sd, -)"
  if [[ -n "${failed}" ]]; then
    echo "merge-when-green: failed: ${failed}" >&2
    exit 1
  fi
  if [[ "${gate}" == pass ]]; then
    behind="$("${gh}" api "repos/{owner}/{repo}/compare/main...${sha}" --jq .behind_by)"
    if [[ "${behind}" != 0 ]]; then
      echo "merge-when-green: behind main by ${behind}; rebase on origin/main and push" >&2
      exit 1
    fi
    # shellcheck disable=SC2310 # nightly_allows only returns a status
    nightly_allows || exit 1
    "${gh}" pr merge "${pr}" --rebase --match-head-commit "${sha}"
    echo "merge-when-green: merged #${pr}"
    exit 0
  fi
  sleep "${poll}"
done
echo "merge-when-green: stopped waiting for ci-gate after ${looks} looks" >&2
exit 1
