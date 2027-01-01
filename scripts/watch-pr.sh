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
#       14  gh failed on five looks in a row
#
# It waits for a run of ci.yml on the pull request's head commit, passing
# over an older commit's and cancelled runs. A job that had already failed
# when the watch began is not news; one failing after it is.
#
# A look that gh fails (the network, a rate limit) is tried again at the
# next one; only five failed looks in a row end the watch, so a blip isn't
# taken for an event.
#
# Seams: GH replaces gh; WATCH_PR_POLL replaces the 60 seconds between
# looks; WATCH_PR_LOOKS replaces the 600 looks (ten hours) it makes;
# WATCH_PR_RETRIES replaces the five failed looks in a row it allows.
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

readonly retries="${WATCH_PR_RETRIES:-5}"

errors="$(mktemp)"
readonly errors
trap 'rm -f "${errors}"' EXIT

# pull_request prints "<head sha> <branch>" of the pull request.
pull_request() {
  "${gh}" pr view "${pr}" --json headRefOid,headRefName \
    -q '"\(.headRefOid) \(.headRefName)"'
}

# newest_run prints "<run id> <attempt> <head sha>" of the branch's newest
# run of ci.yml that wasn't cancelled.
newest_run() {
  "${gh}" run list --branch "${branch}" --workflow ci.yml --limit 5 \
    --json databaseId,attempt,headSha,conclusion \
    -q '[.[] | select(.conclusion != "cancelled")][0] | "\(.databaseId) \(.attempt) \(.headSha)"'
}

# failed_jobs prints the names of a run's failed jobs, those that timed
# out among them, separated by "; ".
#   failed_jobs <run id>
failed_jobs() {
  "${gh}" run view "$1" --json jobs \
    -q '[.jobs[] | select(.conclusion == "failure" or .conclusion == "timed_out") | .name] | join("; ")'
}

# run_state prints "<status> <conclusion>" of a run.
#   run_state <run id>
run_state() {
  "${gh}" run view "$1" --json status,conclusion -q '"\(.status) \(.conclusion)"'
}

# gh_failed counts a look gh failed, and ends the watch after ${retries}
# in a row, with gh's last words.
gh_failed() {
  failed_looks=$((failed_looks + 1))
  if ((failed_looks >= retries)); then
    echo "watch-pr: gh failed ${failed_looks} times in a row: $(tail -n 1 "${errors}")" >&2
    exit 14
  fi
}

head_sha=""
branch=""
first=""
seen_failures=""
failed_looks=0
# shellcheck disable=SC2310 # each question's failure is handled where asked
for ((look = 1; look <= looks; look++)); do
  ((look == 1)) || sleep "${poll}"
  if [[ -z "${head_sha}" ]]; then
    if ! pr_now="$(pull_request 2>"${errors}")" || [[ -z "${pr_now}" ]]; then
      gh_failed
      continue
    fi
    read -r head_sha branch <<<"${pr_now}"
  fi
  if ! now="$(newest_run 2>"${errors}")" || [[ -z "${now}" ]]; then
    gh_failed
    continue
  fi
  run="${now%% *}"
  if [[ -z "${first}" && "${now##* }" == "${head_sha}" ]]; then
    if ! seen_failures="$(failed_jobs "${run}" 2>"${errors}")"; then
      gh_failed
      continue
    fi
    first="${now}"
  fi
  if [[ -z "${first}" ]]; then
    # Only the head commit's run is this watch's.
    failed_looks=0
    continue
  fi
  if [[ "${now}" != "${first}" ]]; then
    echo "watch-pr: new run or attempt: ${now} (was ${first})"
    exit 12
  fi
  if ! failures="$(failed_jobs "${run}" 2>"${errors}")" \
    || ! state="$(run_state "${run}" 2>"${errors}")" || [[ -z "${state}" ]]; then
    gh_failed
    continue
  fi
  failed_looks=0
  read -r status conclusion <<<"${state}"
  # The run's end comes first: its last jobs often fail in the look it
  # ends, and are then the end's news.
  if [[ "${status}" == completed ]]; then
    echo "watch-pr: run ${run} completed: ${conclusion}${failures:+ (failed: ${failures})}"
    [[ "${conclusion}" == success ]] || exit 10
    exit 0
  fi
  if [[ -n "${failures}" && "${failures}" != "${seen_failures}" ]]; then
    echo "watch-pr: job failed in run ${run}: ${failures}; the run goes on"
    exit 11
  fi
done
echo "watch-pr: stopped watching after ${looks} looks, with nothing new" >&2
exit 13
