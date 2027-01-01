#!/usr/bin/env bash
#
# Tests for watch-pr.sh, with a stand-in for gh that answers each kind of
# question in JSON from a file of answers, one a look, the last repeated,
# and applies the script's own -q filter with jq: a job that fails, mid-run
# or as the run ends, a run that completes, a new attempt, a failure seen
# before the watch began, the run of an older commit, a cancelled run, a
# watch that runs out, and gh failing, for a moment or in a row.
#
# Usage:
#   scripts/watch-pr_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly watch="${here}/watch-pr.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

readonly answers="${workdir}/answers"
mkdir -p "${answers}"

# The stand-in for gh. Each kind of question (pr, runs, jobs, status) reads
# the next line of its file in ${answers}, repeats the last one once they
# run out, and prints it through the question's -q filter; a line of
# !gh-fails fails as gh does when it can't reach GitHub.
fake_gh="${workdir}/gh"
cat >"${fake_gh}" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
filter=.
previous=""
for arg in "$@"; do
  case "${previous}" in -q | --jq) filter="${arg}" ;; esac
  previous="${arg}"
done
case "$*" in
  "pr view"*) kind=pr ;;
  "run list"*) kind=runs ;;
  "run view"*jobs*) kind=jobs ;;
  "run view"*status*) kind=status ;;
  *) echo "fake gh: unexpected: $*" >&2; exit 64 ;;
esac
count_file="${ANSWERS}/${kind}.count"
count=$(( $(cat "${count_file}" 2>/dev/null || echo 0) + 1 ))
echo "${count}" >"${count_file}"
lines=$(wc -l <"${ANSWERS}/${kind}")
(( count <= lines )) || count=${lines}
line="$(sed -n "${count}p" "${ANSWERS}/${kind}")"
if [[ "${line}" == '!gh-fails' ]]; then
  echo "error connecting to api.github.com" >&2
  exit 1
fi
jq -r "${filter}" <<<"${line}"
EOF
chmod +x "${fake_gh}"
readonly fake_gh

# answer <kind> <json>... sets the answers to one kind of question.
answer() {
  local kind="$1"
  shift
  printf '%s\n' "$@" >"${answers}/${kind}"
  rm -f "${answers}/${kind}.count"
}

# as_json <jq program> <text>... prints each text through the program, a
# line each, leaving !gh-fails as it is.
as_json() {
  local program="$1" text
  shift
  for text in "$@"; do
    if [[ "${text}" == '!gh-fails' ]]; then
      echo "${text}"
    else
      jq -R -c "${program}" <<<"${text}"
    fi
  done
}

# pull_request answers the pull request's head commit, on a feature
# branch.
pull_request() {
  answer pr "$(as_json '{headRefOid: ., headRefName: "feat/example"}' "$@")"
}

# runs answers the branch's newest runs of ci.yml, a look a text, each
# "<run id> <attempt> <head sha>[ <conclusion>]"; several runs in a look
# are separated by ", ", newest first.
runs() {
  local program='split(", ") | map(split(" ") | {databaseId: (.[0] | tonumber),
    attempt: (.[1] | tonumber), headSha: .[2], conclusion: (.[3] // "")})'
  answer runs "$(as_json "${program}" "$@" | paste -s -d '\n' -)"
}

# jobs answers a run's jobs that ended badly, a look a text, each
# "<name>[:<conclusion>]" separated by "; ", failure unless said.
jobs() {
  local program='split("; ") | map(select(length > 0) | split(":")
    | {name: .[0], conclusion: (.[1] // "failure")}) | {jobs: .}'
  answer jobs "$(as_json "${program}" "$@" | paste -s -d '\n' -)"
}

# status answers a run's "<status> <conclusion>", a look a text.
status() {
  local program='split(" ") | {status: .[0], conclusion: (.[1] // "")}'
  answer status "$(as_json "${program}" "$@" | paste -s -d '\n' -)"
}

# given sets every answer at once: the head, the runs listed, the failed
# jobs and the run's status (a kind with more looks goes after).
given() {
  pull_request "$1"
  runs "$2"
  jobs "$3"
  status "$4"
}

readonly watching=(env GH="${fake_gh}" ANSWERS="${answers}" WATCH_PR_POLL=0
  WATCH_PR_LOOKS=5 "${watch}")

given abc "11 1 abc" "" "in_progress"
jobs "" "lint"
expect_output 11 "a job that fails ends the watch" \
  "job failed in run 11: lint" "${watching[@]}" 12

given abc "11 1 abc" "" "in_progress"
jobs "" "UI tests (2):timed_out"
expect_output 11 "a job that times out ends the watch" \
  "job failed in run 11: UI tests (2)" "${watching[@]}" 12

given abc "11 1 abc" "" "in_progress"
jobs "" "" "lint"
status "in_progress" "completed failure"
expect_output 10 "a job that fails as the run ends is the end's news, not a failure mid-run" \
  "run 11 completed: failure (failed: lint)" "${watching[@]}" 12

given abc "11 1 abc" "" "in_progress"
status "in_progress" "completed success"
expect_output pass "a run that completes ends the watch" \
  "run 11 completed: success" "${watching[@]}" 12

given abc "11 1 abc" "" "in_progress"
runs "11 1 abc" "11 2 abc"
expect_output 12 "a new attempt ends the watch" \
  "new run or attempt: 11 2 abc (was 11 1 abc)" "${watching[@]}" 12

given abc "11 2 abc" "lint" "in_progress"
status "in_progress" "completed failure"
expect_output 10 "a failure seen as the watch began is not news; the end is" \
  "run 11 completed: failure" "${watching[@]}" 12

given abc "10 1 old" "" "completed success"
runs "10 1 old" "11 1 abc"
expect_output pass "an older commit's run is passed over until the head's starts" \
  "run 11 completed: success" "${watching[@]}" 12

given abc "12 1 abc cancelled, 11 1 abc" "" "in_progress"
status "in_progress" "completed success"
expect_output pass "a cancelled run is passed over for the one before it" \
  "run 11 completed: success" "${watching[@]}" 12

given abc "11 1 abc" "" "in_progress"
expect_output 13 "a watch that sees nothing happen stops at its limit" \
  "stopped watching after 5 looks" "${watching[@]}" 12

given abc "11 1 abc" "" "in_progress"
runs "11 1 abc" '!gh-fails' "11 1 abc"
status "in_progress" "completed success"
expect_output pass "gh failing for a moment on the runs is looked at again" \
  "run 11 completed: success" "${watching[@]}" 12

given abc "11 1 abc" "" "in_progress"
pull_request '!gh-fails' abc
status "completed success"
expect_output pass "gh failing for a moment on the pull request is looked at again" \
  "run 11 completed: success" "${watching[@]}" 12

given abc "11 1 abc" "" "in_progress"
jobs "" '!gh-fails' ""
status "in_progress" '!gh-fails' "completed success"
expect_output pass "gh failing for a moment on a run's jobs or status is looked at again" \
  "run 11 completed: success" "${watching[@]}" 12

given abc "11 1 abc" "" "in_progress"
runs "11 1 abc" '!gh-fails' "11 1 abc" '!gh-fails' "11 1 abc"
status "in_progress" "in_progress" "completed success"
expect_output pass "gh failing on looks apart, not in a row, doesn't stop the watch" \
  "run 11 completed: success" env WATCH_PR_RETRIES=2 "${watching[@]}" 12

given abc '!gh-fails' "" "in_progress"
expect_output 14 "gh failing on every look in a row stops the watch, saying so" \
  "gh failed 3 times in a row: error connecting to api.github.com" \
  env WATCH_PR_RETRIES=3 "${watching[@]}" 12

given abc "11 1 abc" "" "in_progress"
expect_output 2 "a pull request that isn't a number prints the usage" \
  "Usage:" "${watching[@]}" twelve
expect_output 2 "no pull request prints the usage" "Usage:" "${watch}"

finish_tests
