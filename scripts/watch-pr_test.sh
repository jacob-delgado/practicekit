#!/usr/bin/env bash
#
# Tests for watch-pr.sh, with a stand-in for gh that answers each kind of
# question from a file of answers, one a look, the last repeated: a job
# that fails, a run that completes, a new attempt, a failure seen before
# the watch began, the run of an older commit, and a watch that runs out.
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

# The stand-in for gh. Each kind of question (head, runs, jobs, status)
# reads the next line of its file in ${answers}, and repeats the last one
# once they run out.
fake_gh="${workdir}/gh"
cat >"${fake_gh}" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
case "$*" in
  "pr view"*headRefOid*) kind=head ;;
  "pr view"*headRefName*) echo "feat/example"; exit 0 ;;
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
sed -n "${count}p" "${ANSWERS}/${kind}"
EOF
chmod +x "${fake_gh}"
readonly fake_gh

# answer <kind> <line>... sets the answers to one kind of question.
answer() {
  local kind="$1"
  shift
  printf '%s\n' "$@" >"${answers}/${kind}"
  rm -f "${answers}/${kind}.count"
}

# given sets every answer at once: the head, the runs listed, the failed
# jobs and the run's status, one line each (a kind with more goes after).
given() {
  answer head "$1"
  answer runs "$2"
  answer jobs "$3"
  answer status "$4"
}

readonly watching=(env GH="${fake_gh}" ANSWERS="${answers}" WATCH_PR_POLL=0
  WATCH_PR_LOOKS=5 "${watch}")

given abc "11 1 abc" "" "in_progress "
answer jobs "" "lint"
expect_output pass "a job that fails ends the watch" \
  "job failed in run 11: lint" "${watching[@]}" 12

given abc "11 1 abc" "" "in_progress "
answer status "in_progress " "completed success"
expect_output pass "a run that completes ends the watch" \
  "run 11 completed: success" "${watching[@]}" 12

given abc "11 1 abc" "" "in_progress "
answer runs "11 1 abc" "11 2 abc"
expect_output pass "a new attempt ends the watch" \
  "new run or attempt: 11 2 abc (was 11 1 abc)" "${watching[@]}" 12

given abc "11 2 abc" "lint" "in_progress "
answer status "in_progress " "completed failure"
expect_output pass "a failure seen as the watch began is not news; the end is" \
  "run 11 completed: failure" "${watching[@]}" 12

given abc "10 1 old" "" "completed success"
answer runs "10 1 old" "11 1 abc"
expect_output pass "an older commit's run is passed over until the head's starts" \
  "run 11 completed: success" "${watching[@]}" 12

given abc "11 1 abc" "" "in_progress "
expect_output 1 "a watch that sees nothing happen stops at its limit" \
  "stopped watching after 5 looks" "${watching[@]}" 12

given abc "11 1 abc" "" "in_progress "
expect_output 2 "a pull request that isn't a number prints the usage" \
  "Usage:" "${watching[@]}" twelve
expect_output 2 "no pull request prints the usage" "Usage:" "${watch}"

finish_tests
