#!/usr/bin/env bash
#
# Reruns the failed jobs of an attempt of CI whose only failures are UI
# parts whose runner froze, and changes nothing otherwise. The window
# server of GitHub's macOS runners deadlocks now and then in the virtual
# machine's GPU driver (again and again on 2026-12-14), and
# run-watching-window-server.sh stops such a part, saying so in an error
# annotation. The commit isn't to blame, so the same jobs on fresh runners
# are the fix; .github/workflows/rerun-frozen-parts.yml calls this as a CI
# run fails. A run is left for a person when anything else failed (lint,
# the unit tests, the Swift scan, the Thread Sanitizer run, a UI part the
# watchdog didn't stop, as one whose test failed or that ran past its
# limit), and when its branch has a newer commit or is gone: a rerun of
# a run a newer one has replaced would cancel that newer one, which shares
# its concurrency group. The nightly run is rerun whatever main holds
# since: no other run shares its group. A part where a test failed before
# the window server froze is rerun, since the watchdog's error is there
# and its unfinished result bundle can't say more; a real failure shows
# again on the rerun.
#
# Usage:
#   scripts/rerun-frozen-parts.sh <run-id> <attempt>
#     prints what it decided and why, in one line, and exits 0; exits 1
#     when GitHub can't answer, or refuses the rerun with no newer attempt
#     to account for it; 2 on a wrong argument
#
# A run is rerun by itself twice at most, at its first and second
# attempts: a freeze can strike a fresh runner too, but a third in a row
# is no longer chance, and each rerun holds a macOS runner for over half
# an hour while other pull requests wait. The workflow starts no runner
# past the same cap. ci-gate fails whenever a part does, so its failure
# doesn't count against a rerun. gh reads GH_TOKEN, and the repository
# from GH_REPO or this checkout.
set -euo pipefail

usage() {
  sed -n '/^# Usage:/,/^#$/{/^# Usage:/d;/^#$/d;s/^# \{0,1\}//;p;}' "$0" >&2
  exit 2
}

(($# == 2)) || usage
readonly run="$1" attempt="$2"
# No leading 0, which bash would read as octal.
if [[ ! "${run}" =~ ^[1-9][0-9]*$ ]]; then
  echo "rerun-frozen-parts: '${run}' is not a run id" >&2
  exit 2
fi
if [[ ! "${attempt}" =~ ^[1-9][0-9]*$ ]]; then
  echo "rerun-frozen-parts: '${attempt}' is not an attempt, which counts from 1" >&2
  exit 2
fi

readonly most_reruns=2
# What the watchdog's error annotation starts with as it stops a part, and
# how ci.yml names a part and the gate.
readonly watchdog_said="run-watching-window-server: the window server stopped answering"
readonly ui_part="UI tests and accessibility audit (" gate="ci-gate"

# decided prints the one line that says what was done with the run, and why.
#   decided <what> <why>
decided() {
  echo "rerun-frozen-parts: run ${run}, attempt ${attempt}: $1, since $2."
}

# branch_tip prints the commit at the head of a branch, or nothing when
# the branch is gone.
#   branch_tip <branch>
branch_tip() {
  local path answer
  path="$(jq -rn --arg branch "$1" '$branch | @uri')"
  if answer="$(gh api "repos/{owner}/{repo}/branches/${path}")"; then
    jq -r '.commit.sha' <<<"${answer}"
  elif [[ "$(jq -r '.status? // empty' <<<"${answer}" 2>/dev/null)" != 404 ]]; then
    return 1
  fi
}

if ((attempt > most_reruns)); then
  decided "left as it is" "CI reruns a run by itself twice at most; a person looks into a third failure"
  exit 0
fi

the_run="$(gh api "repos/{owner}/{repo}/actions/runs/${run}")"
latest="$(jq -r '.run_attempt' <<<"${the_run}")"
if [[ "${latest}" != "${attempt}" ]]; then
  decided "left as it is" "attempt ${latest} has started since"
  exit 0
fi

# The jobs that neither passed nor were skipped, one a line: id, tab, name.
failed="$(gh api --paginate "repos/{owner}/{repo}/actions/runs/${run}/attempts/${attempt}/jobs?per_page=100" \
  | jq -rs '.[].jobs[]
    | select(.conclusion != "success" and .conclusion != "skipped" and .conclusion != "neutral")
    | [.id, .name] | @tsv')"

# Each failed job is a part the watchdog stopped, the gate, or anything else.
frozen="" others=""
while IFS=$'\t' read -r id name; do
  [[ -n "${id}" ]] || continue
  case "${name}" in
    "${gate}") ;;
    "${ui_part}"*)
      annotations="$(gh api --paginate "repos/{owner}/{repo}/check-runs/${id}/annotations?per_page=100")"
      stops="$(jq -s --arg said "${watchdog_said}" \
        '[.[][] | select(.annotation_level == "failure" and (.message | startswith($said)))] | length' \
        <<<"${annotations}")"
      if ((stops > 0)); then
        frozen="${frozen:+${frozen}, }${name}"
      else
        others="${others:+${others}, }${name}"
      fi
      ;;
    *) others="${others:+${others}, }${name}" ;;
  esac
done <<<"${failed}"

if [[ -z "${failed}" ]]; then
  decided "left as it is" "none of its jobs failed"
  exit 0
fi
if [[ -n "${others}" ]]; then
  decided "left as it is" "${others} failed for a reason other than a frozen window server"
  exit 0
fi
if [[ -z "${frozen}" ]]; then
  decided "left as it is" "no UI part froze"
  exit 0
fi

# head_branch is the branch the run ran on: a pull request's own, not its
# merge with the base, and main for a push or the nightly run. The
# nightly run is the one scheduled run on main, in a concurrency group
# of its own, so a commit merged since cancels nothing it would start:
# it is rerun on the commit it ran, whatever main holds now.
if [[ "$(jq -r '.event' <<<"${the_run}")" != schedule ]]; then
  branch="$(jq -r '.head_branch' <<<"${the_run}")"
  tip="$(branch_tip "${branch}")"
  if [[ -z "${tip}" ]]; then
    decided "left as it is" "its branch, ${branch}, no longer exists"
    exit 0
  fi
  if [[ "${tip}" != "$(jq -r '.head_sha' <<<"${the_run}")" ]]; then
    decided "left as it is" "its branch, ${branch}, has moved on to a newer commit"
    exit 0
  fi
fi

if ! gh api --method POST "repos/{owner}/{repo}/actions/runs/${run}/rerun-failed-jobs" >/dev/null; then
  # Refused because a person reran the run after this read it: their
  # rerun is the one this would have started.
  latest="$(gh api "repos/{owner}/{repo}/actions/runs/${run}" | jq -r '.run_attempt')"
  if [[ "${latest}" =~ ^[0-9]+$ ]] && ((latest > attempt)); then
    decided "left as it is" "attempt ${latest} has started since"
    exit 0
  fi
  echo "rerun-frozen-parts: GitHub refused to rerun run ${run}'s failed jobs (above)" >&2
  exit 1
fi
decided "reran its failed jobs" "the window server froze in ${frozen}, and nothing else failed but ${gate}"
if [[ "${GITHUB_ACTIONS:-}" == true ]]; then
  echo "::notice::The window server froze in ${frozen}, so run ${run}'s failed jobs run again on fresh runners."
fi
