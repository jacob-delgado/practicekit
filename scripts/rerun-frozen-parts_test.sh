#!/usr/bin/env bash
#
# Tests for rerun-frozen-parts.sh, against attempts of a CI run recorded
# here as GitHub's API answers them, served by a stand-in for `gh` that
# logs what it was asked. A frozen part's annotations are those of a real
# one (job 151603422947 of run 49275173817); one case takes them from the
# watchdog itself, so the two scripts can't drift apart.
#
# Usage:
#   scripts/rerun-frozen-parts_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly rerun="${here}/rerun-frozen-parts.sh"
readonly watchdog="${here}/run-watching-window-server.sh"
readonly workflows="${here}/../.github/workflows"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# The stand-in for gh: answers `gh api` about run 4242, of the branch
# fix/frozen, from the files in the folder FAKE_GH_ANSWERS names, and logs
# every call to FAKE_GH_LOG, and a rerun it starts. A rerun must be a
# POST; one the folder holds `refused` for is refused, after the
# folder's run-after.json, if any, becomes the run (a person's rerun
# started first). A branch with no branch.json is gone. A question with
# no recorded answer fails, as GitHub's would.
mkdir "${workdir}/bin"
cat >"${workdir}/bin/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
call="$*" answers="${FAKE_GH_ANSWERS}"
echo "gh ${call}" >>"${FAKE_GH_LOG}"
case "${call}" in
  *"/actions/runs/4242/rerun-failed-jobs")
    if [[ "${call}" != *"--method POST "* ]]; then
      echo "fake gh: a rerun is a POST, not: ${call}" >&2
      exit 1
    fi
    if [[ -e "${answers}/refused" ]]; then
      if [[ -e "${answers}/run-after.json" ]]; then
        cp "${answers}/run-after.json" "${answers}/run.json"
      fi
      echo '{"message":"This workflow is already running","status":"403"}'
      echo "gh: This workflow is already running (HTTP 403)" >&2
      exit 1
    fi
    echo "GitHub started a rerun of run 4242's failed jobs" >>"${FAKE_GH_LOG}"
    ;;
  *"/actions/runs/4242/attempts/"*"/jobs?per_page=100")
    attempt="${call##*/attempts/}"
    cat "${answers}/jobs-${attempt%%/*}.json"
    ;;
  *"/check-runs/"*"/annotations?per_page=100")
    job="${call##*/check-runs/}"
    cat "${answers}/annotations-${job%%/*}.json"
    ;;
  *"/actions/runs/4242") cat "${answers}/run.json" ;;
  *"/branches/fix%2Ffrozen")
    if [[ ! -e "${answers}/branch.json" ]]; then
      echo '{"message":"Branch not found","status":"404"}'
      echo "gh: Branch not found (HTTP 404)" >&2
      exit 1
    fi
    cat "${answers}/branch.json"
    ;;
  *)
    echo "fake gh: nothing recorded for: ${call}" >&2
    exit 1
    ;;
esac
EOF
chmod +x "${workdir}/bin/gh"
readonly log="${workdir}/gh.log"

# Every job of an attempt of CI, as GitHub names them, each passed.
readonly passing='{"total_count": 13, "jobs": [
  {"id": 1, "name": "Scope", "status": "completed", "conclusion": "success"},
  {"id": 2, "name": "Secret scan", "status": "completed", "conclusion": "success"},
  {"id": 3, "name": "Commit messages", "status": "completed", "conclusion": "success"},
  {"id": 4, "name": "Release SBOM / sbom", "status": "completed", "conclusion": "success"},
  {"id": 5, "name": "Lint, unit tests and coverage", "status": "completed", "conclusion": "success"},
  {"id": 6, "name": "Analyze (swift)", "status": "completed", "conclusion": "success"},
  {"id": 7, "name": "Thread Sanitizer", "status": "completed", "conclusion": "success"},
  {"id": 11, "name": "UI tests and accessibility audit (1 of 4)", "status": "completed", "conclusion": "success"},
  {"id": 12, "name": "UI tests and accessibility audit (2 of 4)", "status": "completed", "conclusion": "success"},
  {"id": 13, "name": "UI tests and accessibility audit (3 of 4)", "status": "completed", "conclusion": "success"},
  {"id": 14, "name": "UI tests and accessibility audit (4 of 4)", "status": "completed", "conclusion": "success"},
  {"id": 20, "name": "UI test coverage", "status": "completed", "conclusion": "success"},
  {"id": 30, "name": "ci-gate", "status": "completed", "conclusion": "success"}
]}'

# What a part the watchdog stopped says, as job 151603422947 of run
# 49275173817 did.
cat >"${workdir}/frozen.json" <<'EOF'
[
  {"annotation_level": "failure", "message": "Process completed with exit code 1."},
  {"annotation_level": "warning", "message": "A UI test hung: ui-hang-samples-1 has where."},
  {"annotation_level": "warning", "message": "The result bundle couldn't be read: the part stopped before its tests ended."},
  {"annotation_level": "failure", "message": "Process completed with exit code 3."},
  {"annotation_level": "failure", "message": "run-watching-window-server: the window server stopped answering (20s unanswered, twice), so no test can reach the screen on this runner. Stopping the tests, which leaves the result bundle unfinished: run this part again on a fresh runner (gh run rerun <run> --failed). The freezes of 2026-12-14 were the virtual machine's GPU driver, not the app; the window server's spindump shows whether this one was too."}
]
EOF
# A part whose test failed (xcodebuild's 65), as job 150477653530 did.
cat >"${workdir}/test-failed.json" <<'EOF'
[
  {"annotation_level": "failure", "message": "Process completed with exit code 65."}
]
EOF
# A part that ran past its step's limit, as job 151438917306 did.
cat >"${workdir}/timed-out.json" <<'EOF'
[
  {"annotation_level": "failure", "message": "Process completed with exit code 1."},
  {"annotation_level": "warning", "message": "A UI test hung: ui-hang-samples-4 has where."},
  {"annotation_level": "failure", "message": "The action 'Run just test-ui-shard \"${SHARD}\" \"${SHARDS}\"' has timed out after 50 minutes."}
]
EOF
# A part that only mentions a freeze in a warning: no stop of the watchdog's.
cat >"${workdir}/frozen-warning.json" <<'EOF'
[
  {"annotation_level": "failure", "message": "Process completed with exit code 65."},
  {"annotation_level": "warning", "message": "run-watching-window-server: the window server stopped answering, said as a warning"}
]
EOF

# The commit run 4242 ran on, still its branch's head unless a case moves
# the branch on.
readonly ran_on="c0ffee0000000000000000000000000000000001"

# record writes, into a folder of its own, what GitHub answers about run
# 4242: that it ran on the head of the branch fix/frozen, that its latest
# attempt is <latest>, and that attempt's jobs, as jobs_of writes them.
#   record <folder> <latest> [<job name>=<conclusion>...]
record() {
  local folder="${workdir}/$1" latest="$2"
  shift 2
  mkdir -p "${folder}"
  jq -n --argjson latest "${latest}" --arg sha "${ran_on}" \
    '{id: 4242, run_attempt: $latest, event: "pull_request", head_branch: "fix/frozen", head_sha: $sha}' \
    >"${folder}/run.json"
  jq -n --arg sha "${ran_on}" '{name: "fix/frozen", commit: {sha: $sha}}' >"${folder}/branch.json"
  jobs_of "$(basename "${folder}")" "${latest}" "$@"
}

# jobs_of writes the jobs of one attempt of run 4242: each passed but
# those named, which ended as given. A name CI has no job of stops the
# test: a typo must not read as a passing job.
#   jobs_of <folder> <attempt> [<job name>=<conclusion>...]
jobs_of() {
  local jobs="${workdir}/$1/jobs-$2.json" job
  shift 2
  printf '%s\n' "${passing}" >"${jobs}"
  for job in "$@"; do
    if ! jq -e --arg name "${job%=*}" 'any(.jobs[]; .name == $name)' "${jobs}" >/dev/null; then
      echo "rerun-frozen-parts_test: CI has no job named '${job%=*}'" >&2
      exit 2
    fi
    jq --arg name "${job%=*}" --arg conclusion "${job##*=}" \
      '.jobs |= map(if .name == $name then .conclusion = $conclusion else . end)' \
      "${jobs}" >"${jobs}.next"
    mv "${jobs}.next" "${jobs}"
  done
}

# says records what a job's check run says, from one of the files above.
#   says <folder> <job id> <annotations file>
says() {
  cp "${workdir}/$3" "${workdir}/$1/annotations-$2.json"
}

readonly part1="UI tests and accessibility audit (1 of 4)"
readonly part2="UI tests and accessibility audit (2 of 4)"
readonly part3="UI tests and accessibility audit (3 of 4)"
readonly part4="UI tests and accessibility audit (4 of 4)"

record one-frozen 1 "${part1}=failure" "UI test coverage=skipped" "ci-gate=failure"
says one-frozen 11 frozen.json

record two-frozen 1 "${part1}=failure" "${part3}=failure" \
  "UI test coverage=skipped" "ci-gate=failure"
says two-frozen 11 frozen.json
says two-frozen 13 frozen.json

record frozen-and-failed 1 "${part1}=failure" "${part2}=failure" \
  "UI test coverage=skipped" "ci-gate=failure"
says frozen-and-failed 11 frozen.json
says frozen-and-failed 12 test-failed.json

record lint 1 "Lint, unit tests and coverage=failure" "ci-gate=failure"

record scan-and-frozen 1 "Analyze (swift)=failure" "${part1}=failure" \
  "UI test coverage=skipped" "ci-gate=failure"
says scan-and-frozen 11 frozen.json

# A race Thread Sanitizer reports is the code's, never the runner's.
record race-and-frozen 1 "Thread Sanitizer=failure" "${part1}=failure" \
  "UI test coverage=skipped" "ci-gate=failure"
says race-and-frozen 11 frozen.json

record timed-out 1 "${part4}=failure" "UI test coverage=skipped" "ci-gate=failure"
says timed-out 14 timed-out.json

record frozen-warning 1 "${part2}=failure" "UI test coverage=skipped" "ci-gate=failure"
says frozen-warning 12 frozen-warning.json

record cancelled-and-frozen 1 "${part1}=failure" "${part2}=cancelled" \
  "UI test coverage=skipped" "ci-gate=failure"
says cancelled-and-frozen 11 frozen.json
says cancelled-and-frozen 12 test-failed.json

record gate-alone 1 "ci-gate=failure"

record passed 1

record second-attempt 2 "${part1}=failure" "UI test coverage=skipped" "ci-gate=failure"
says second-attempt 11 frozen.json

record third-attempt 3 "${part1}=failure" "UI test coverage=skipped" "ci-gate=failure"
says third-attempt 11 frozen.json

# GitHub can't answer about the jobs: their file is missing.
record unreadable 1
rm "${workdir}/unreadable/jobs-1.json"

# Attempt 1 froze alone, but attempt 2, the one asked about, failed lint.
record attempts-differ 2 "Lint, unit tests and coverage=failure" "ci-gate=failure"
jobs_of attempts-differ 1 "${part1}=failure" "UI test coverage=skipped" "ci-gate=failure"
says attempts-differ 11 frozen.json

# A commit was pushed to the run's branch after the run.
record moved-on 1 "${part1}=failure" "UI test coverage=skipped" "ci-gate=failure"
says moved-on 11 frozen.json
jq -n '{name: "fix/frozen", commit: {sha: "c0ffee0000000000000000000000000000000002"}}' \
  >"${workdir}/moved-on/branch.json"

# The nightly run on main, after which a pull request merged: main has
# moved on, but a scheduled run shares no concurrency group with a push's
# or a pull request's, so its rerun cancels none of theirs.
record nightly-moved-on 1 "${part1}=failure" "UI test coverage=skipped" "ci-gate=failure"
says nightly-moved-on 11 frozen.json
jq '.event = "schedule" | .head_branch = "main"' "${workdir}/nightly-moved-on/run.json" \
  >"${workdir}/nightly-moved-on/run.json.next"
mv "${workdir}/nightly-moved-on/run.json.next" "${workdir}/nightly-moved-on/run.json"
jq -n '{name: "main", commit: {sha: "c0ffee0000000000000000000000000000000002"}}' \
  >"${workdir}/nightly-moved-on/branch.json"

# The run's branch was deleted after the run.
record deleted 1 "${part1}=failure" "UI test coverage=skipped" "ci-gate=failure"
says deleted 11 frozen.json
rm "${workdir}/deleted/branch.json"

# GitHub refuses the rerun, as a person's rerun has just started attempt 2.
record refused-for-a-rerun 1 "${part1}=failure" "UI test coverage=skipped" "ci-gate=failure"
says refused-for-a-rerun 11 frozen.json
touch "${workdir}/refused-for-a-rerun/refused"
jq '.run_attempt = 2' "${workdir}/refused-for-a-rerun/run.json" \
  >"${workdir}/refused-for-a-rerun/run-after.json"

# GitHub refuses the rerun, with no newer attempt to account for it.
record refused 1 "${part1}=failure" "UI test coverage=skipped" "ci-gate=failure"
says refused 11 frozen.json
touch "${workdir}/refused/refused"

# decide's own statuses, when the script itself passed: whether GitHub
# started a rerun of the run's failed jobs.
readonly reran=0 left=10

# decide runs the script, as on GitHub, on attempt <attempt> (1 unless
# given) of run 4242 as recorded in <folder>, and returns the script's
# status if it failed, else ${reran} or ${left}.
#   decide <folder> [attempt]
decide() {
  local status=0
  : >"${log}"
  PATH="${workdir}/bin:${PATH}" GITHUB_ACTIONS=true FAKE_GH_ANSWERS="${workdir}/$1" \
    FAKE_GH_LOG="${log}" "${rerun}" 4242 "${2:-1}" || status=$?
  ((status == 0)) || return "${status}"
  if grep -q "GitHub started a rerun of run 4242's failed jobs" "${log}"; then
    return "${reran}"
  fi
  return "${left}"
}

# from_the_watchdog records a part stopped by the watchdog as it is today:
# its annotation is the error line it prints on GitHub as it stops a run
# whose window server never answers. It then decides on that part.
from_the_watchdog() {
  local folder="${workdir}/from-the-watchdog" line
  record from-the-watchdog 1 "${part1}=failure" "UI test coverage=skipped" "ci-gate=failure"
  env GITHUB_ACTIONS=true WINDOW_SERVER_EVERY=1 WINDOW_SERVER_DEADLINE=1 \
    WINDOW_SERVER_PROBE="sleep 60" "${watchdog}" sleep 60 2>"${folder}/watchdog.out" || true
  line="$(grep '^::error::' "${folder}/watchdog.out" | head -1)" || {
    echo "the watchdog said no error; it said:"
    cat "${folder}/watchdog.out"
  }
  jq -n --arg message "${line#::error::}" \
    '[{annotation_level: "failure", message: "Process completed with exit code 3."},
      {annotation_level: "failure", message: $message}]' >"${folder}/annotations-11.json"
  decide from-the-watchdog
}

# names_match fails unless ci.yml still names its workflow, its UI parts
# and its gate as the script and its workflow look for them.
names_match() {
  local unmatched=0
  grep -qx 'name: CI' "${workflows}/ci.yml" || {
    echo "ci.yml's workflow isn't named CI"
    unmatched=1
  }
  grep -qF 'name: UI tests and accessibility audit (' "${workflows}/ci.yml" || {
    echo "ci.yml's UI parts aren't named UI tests and accessibility audit (N of M)"
    unmatched=1
  }
  grep -qx '    name: ci-gate' "${workflows}/ci.yml" || {
    echo "ci.yml's gate isn't named ci-gate"
    unmatched=1
  }
  grep -qF 'workflows: [CI]' "${workflows}/rerun-frozen-parts.yml" || {
    echo "rerun-frozen-parts.yml doesn't follow CI"
    unmatched=1
  }
  return "${unmatched}"
}

expect_output "${reran}" "one frozen part and the gate it failed: rerun" \
  "the window server froze in ${part1}" decide one-frozen
expect_output "${reran}" "and a notice names the part on the run" \
  "::notice::The window server froze in ${part1}" decide one-frozen
expect_output "${reran}" "two frozen parts: rerun, naming both" \
  "froze in ${part1}, ${part3}" decide two-frozen
expect_output "${left}" "a frozen part and a test that failed in another: left" \
  "${part2} failed for a reason other than a frozen window server" \
  decide frozen-and-failed
expect_output "${left}" "a lint failure: left" \
  "Lint, unit tests and coverage failed for a reason other than a frozen window server" \
  decide lint
expect_output "${left}" "the Swift scan's failure beside a frozen part: left" \
  "Analyze (swift) failed for a reason other" decide scan-and-frozen
expect_output "${left}" "Thread Sanitizer's failure beside a frozen part: left" \
  "Thread Sanitizer failed for a reason other" decide race-and-frozen
expect_output "${left}" "a part that ran past its limit, not frozen: left" \
  "${part4} failed for a reason other" decide timed-out
expect_output "${left}" "a part that mentions a freeze only in a warning: left" \
  "${part2} failed for a reason other" decide frozen-warning
expect_output "${left}" "a cancelled part beside a frozen one: left" \
  "${part2} failed for a reason other" decide cancelled-and-frozen
expect_output "${left}" "the gate alone failed: left" "no UI part froze" decide gate-alone
expect_output "${left}" "nothing failed: left" "none of its jobs failed" decide passed
expect_exit "${reran}" "the second attempt froze too: rerun once more" \
  decide second-attempt 2
expect_output "${left}" "the third attempt froze too: left for a person" \
  "CI reruns a run by itself twice at most" decide third-attempt 3
expect_output "${left}" "an attempt that's no longer the run's latest: left" \
  "attempt 2 has started since" decide second-attempt 1
expect_exit "${reran}" "a part the watchdog stops today: rerun" from_the_watchdog
expect_exit pass "ci.yml names its jobs as the script looks for them" names_match
expect_exit pass "the workflow starts no rerun past the script's two" \
  grep -qF 'run_attempt <= 2' "${workflows}/rerun-frozen-parts.yml"
expect_exit pass "and none of a fork's run" \
  grep -qF 'head_repository.full_name == github.repository' "${workflows}/rerun-frozen-parts.yml"
expect_output "${left}" "the attempt asked about is the one read" \
  "Lint, unit tests and coverage failed for a reason other" decide attempts-differ 2
expect_output "${left}" "a branch with a newer commit since: left" \
  "its branch, fix/frozen, has moved on to a newer commit" decide moved-on
expect_exit "${reran}" "a nightly run whose main has moved on since: rerun" \
  decide nightly-moved-on
expect_output "${left}" "a branch deleted since: left" \
  "its branch, fix/frozen, no longer exists" decide deleted
expect_output "${left}" "a rerun refused as a person's has started: left" \
  "attempt 2 has started since" decide refused-for-a-rerun
expect_output 1 "a rerun refused for no reason seen: fails" \
  "GitHub refused to rerun run 4242's failed jobs" decide refused
expect_exit 1 "GitHub that can't answer fails, deciding nothing" decide unreadable
expect_exit 2 "no arguments" "${rerun}"
expect_output 2 "a run that is not a number" "is not a run id" "${rerun}" soon 1
expect_output 2 "an attempt that is not a number" "is not an attempt" "${rerun}" 4242 0

finish_tests
