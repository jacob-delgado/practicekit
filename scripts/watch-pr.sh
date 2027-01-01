#!/usr/bin/env bash
#
# Watches a pull request's CI and exits, saying why, at the first thing
# someone waiting on it must hear: a job failing, a new run or attempt
# starting, or the run completing. An agent runs it in the background
# after every push, so a promise to report on CI is kept for a failure
# too, not only for the merge; restart it after reading each result.
#
# Usage:
#   scripts/watch-pr.sh <pull request number>
#     exits at the first event, saying what it was, with
#       0   the run completed green
#       10  the run completed, not green
#       11  a job failed while the run goes on
#       12  a new run or attempt started
#       13  nothing happened in its looks
#
# It waits for a run of ci.yml on the pull request's head commit, passing
# over an older commit's and cancelled runs. A job that had already failed
# when the watch began is not news; one failing after it is.
#
# Seams: GH replaces gh; WATCH_PR_POLL replaces the 60 seconds between
# looks; WATCH_PR_LOOKS replaces the 600 looks (ten hours) it makes.
set -euo pipefail

usage() {
  sed -n '/^# Usage:/,/^#$/{/^#$/d;s/^# \{0,1\}//;p;}' "$0" >&2
  exit 2
}

(($# == 1)) || usage
[[ "$1" =~ ^[1-9][0-9]*$ ]] || usage
readonly pr="$1"
readonly gh="${GH:-gh}"
readonly poll="${WATCH_PR_POLL:-60}"
readonly looks="${WATCH_PR_LOOKS:-600}"

head_sha="$("${gh}" pr view "${pr}" --json headRefOid -q .headRefOid)"
readonly head_sha
branch="$("${gh}" pr view "${pr}" --json headRefName -q .headRefName)"
readonly branch

# newest_run prints "<run id> <attempt> <head sha>" of the branch's newest
# run of ci.yml that wasn't cancelled.
newest_run() {
  "${gh}" run list --branch "${branch}" --workflow ci.yml --limit 5 \
    --json databaseId,attempt,headSha,conclusion \
    -q '[.[] | select(.conclusion != "cancelled")][0] | "\(.databaseId) \(.attempt) \(.headSha)"'
}

# failed_jobs prints the names of a run's failed jobs, separated by "; ".
#   failed_jobs <run id>
failed_jobs() {
  "${gh}" run view "$1" --json jobs \
    -q '[.jobs[] | select(.conclusion == "failure") | .name] | join("; ")'
}

first=""
seen_failures=""
for ((look = 1; look <= looks; look++)); do
  now="$(newest_run)"
  run="${now%% *}"
  if [[ -z "${first}" ]]; then
    # Only the head commit's run is this watch's.
    if [[ "${now##* }" != "${head_sha}" ]]; then
      sleep "${poll}"
      continue
    fi
    first="${now}"
    seen_failures="$(failed_jobs "${run}")"
  elif [[ "${now}" != "${first}" ]]; then
    echo "watch-pr: new run or attempt: ${now} (was ${first})"
    exit 12
  fi
  failures="$(failed_jobs "${run}")"
  read -r status conclusion <<<"$("${gh}" run view "${run}" --json status,conclusion \
    -q '"\(.status) \(.conclusion)"')" || true
  if [[ -n "${failures}" && "${failures}" != "${seen_failures}" ]]; then
    echo "watch-pr: job failed in run ${run}: ${failures} (${status})"
    exit 11
  fi
  if [[ "${status}" == completed ]]; then
    echo "watch-pr: run ${run} completed: ${conclusion}"
    [[ "${conclusion}" == success ]] || exit 10
    exit 0
  fi
  sleep "${poll}"
done
echo "watch-pr: stopped watching after ${looks} looks, with nothing new" >&2
exit 13
