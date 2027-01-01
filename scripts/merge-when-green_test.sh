#!/usr/bin/env bash
#
# Tests for merge-when-green.sh, with a stand-in for gh that answers each
# kind of question from numbered files, one a look, the last repeated: a
# green pull request merged, one already closed, a moved head, a failed
# job, a cancelled run's red checks, a UI part left to its rerun, a branch
# behind main, and a red nightly run, found and not found.
#
# Usage:
#   scripts/merge-when-green_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly merge="${here}/merge-when-green.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

readonly answers="${workdir}/answers"
readonly sha=0123456789abcdef0123456789abcdef01234567

# The stand-in for gh. Each kind of question answers with the file
# ${answers}/<kind>.<n> for its nth asking, or its last one; a merge
# writes what it was asked into ${answers}/merged.
fake_gh="${workdir}/gh"
cat >"${fake_gh}" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
case "$*" in
  "pr view"*" state "*) kind=state ;;
  "pr view"*headRefOid*) kind=head ;;
  "pr checks"*) kind=checks ;;
  "run view "[0-9]*conclusion*) kind="conclusion-$3" ;;
  "api repos/{owner}/{repo}/compare/main..."*) kind=behind ;;
  "run list"*schedule*"--status completed"*) kind=nightly ;;
  # A nightly run still going, which only a list of every status holds.
  "run list"*schedule*) echo " 93"; exit 0 ;;
  "pr merge"*) echo "$*" >"${ANSWERS}/merged"; exit 0 ;;
  *) echo "fake gh: unexpected: $*" >&2; exit 64 ;;
esac
count_file="${ANSWERS}/${kind}.count"
count=$(( $(cat "${count_file}" 2>/dev/null || echo 0) + 1 ))
echo "${count}" >"${count_file}"
while (( count > 1 )) && [[ ! -e "${ANSWERS}/${kind}.${count}" ]]; do
  count=$((count - 1))
done
cat "${ANSWERS}/${kind}.${count}"
EOF
chmod +x "${fake_gh}"
readonly fake_gh

# answer <kind> <text>... sets the answers to one kind of question, the
# first text for the first asking, and so on.
answer() {
  local kind="$1" n=0
  shift
  rm -f "${answers}/${kind}".*
  for text in "$@"; do
    n=$((n + 1))
    printf '%s' "${text}" >"${answers}/${kind}.${n}"
  done
}

# green sets a pull request that may merge: open at ${sha}, a green gate in
# run 7, current with main, and a green nightly run.
green() {
  rm -rf "${answers}"
  mkdir -p "${answers}"
  answer state $'OPEN\n'
  answer head "${sha}"$'\n'
  answer checks $'pass\tci-gate\thttps://example.com/actions/runs/7/job/1\npass\tlint\thttps://example.com/actions/runs/7/job/2\n'
  answer conclusion-7 $'success\n'
  answer behind $'0\n'
  answer nightly $'success 90\n'
}

readonly merging=(env GH="${fake_gh}" ANSWERS="${answers}" MERGE_POLL=0
  MERGE_LOOKS=3 "${merge}" 12 "${sha}")

# merged_as_asked runs the script and fails unless gh was asked to merge
# by rebase at the commit given.
merged_as_asked() {
  "$@"
  if [[ "$(cat "${answers}/merged" 2>/dev/null)" != *"--rebase --match-head-commit ${sha}"* ]]; then
    echo "gh wasn't asked to merge by rebase at ${sha}"
    return 99
  fi
}

# not_merged runs the script and fails if gh was asked to merge.
not_merged() {
  local status=0
  "$@" || status=$?
  if [[ -e "${answers}/merged" ]]; then
    echo "merged anyway"
    return 99
  fi
  return "${status}"
}

green
expect_output pass "a green, current pull request merges" "merged #12" \
  merged_as_asked "${merging[@]}"

green
answer state $'MERGED\n'
expect_output pass "a pull request merged already has nothing to merge" \
  "#12 is MERGED; nothing to merge" not_merged "${merging[@]}"

green
answer state $'CLOSED\n'
expect_output 1 "a pull request closed without merging fails" \
  "#12 was closed without merging" not_merged "${merging[@]}"

green
answer head $'def\n'
expect_output 1 "a head that moved isn't merged" "head moved to def" \
  not_merged "${merging[@]}"

green
answer checks $'fail\tci-gate\thttps://example.com/actions/runs/7/job/1\nfail\tlint\thttps://example.com/actions/runs/7/job/2\n'
expect_output 1 "a failed job stops the wait" "failed: lint" \
  not_merged "${merging[@]}"

green
answer checks $'fail\tci-gate\thttps://example.com/actions/runs/6/job/1\nfail\tlint\thttps://example.com/actions/runs/6/job/2\npass\tci-gate\thttps://example.com/actions/runs/7/job/3\n'
answer conclusion-6 $'cancelled\n'
expect_output pass "a cancelled run's red checks are passed over" "merged #12" \
  merged_as_asked "${merging[@]}"

green
answer checks $'fail\tci-gate\thttps://example.com/actions/runs/7/job/1\nfail\tUI tests (2)\thttps://example.com/actions/runs/7/job/2\n'
expect_output 1 "a failed UI part waits for its rerun, then the wait runs out" \
  "stopped waiting for ci-gate after 3 looks" not_merged "${merging[@]}"

green
answer checks $'pending\tci-gate\thttps://example.com/actions/runs/7/job/1\n' \
  $'pass\tci-gate\thttps://example.com/actions/runs/7/job/1\n'
expect_output pass "a pending gate is waited for" "merged #12" \
  merged_as_asked "${merging[@]}"

green
answer behind $'3\n'
expect_output 1 "a branch behind main isn't merged" "behind main by 3" \
  not_merged "${merging[@]}"

green
expect_output pass "a nightly run still going doesn't hold it; the last finished one decides" \
  "merged #12" "${merging[@]}"

green
answer nightly $'failure 91\n'
expect_output 1 "a red nightly run holds the merge" \
  "the last nightly run on main isn't green (failure 91)" not_merged "${merging[@]}"

# cause_fixed runs the script naming the red nightly run as fixed.
cause_fixed() {
  NIGHTLY_CAUSE_FIXED="$1" merged_as_asked "${merging[@]}"
}
green
answer nightly $'failure 91\n'
expect_output pass "a red nightly run whose cause is fixed on main doesn't hold it" \
  "its cause fixed on main" cause_fixed 91
green
answer nightly $'failure 92\n'
expect_output fail "a newer red nightly run than the one fixed holds it" \
  "isn't green (failure 92)" cause_fixed 91

expect_output 2 "a commit that isn't a full SHA prints the usage" "Usage:" \
  env GH="${fake_gh}" "${merge}" 12 main
expect_output 2 "no arguments print the usage" "Usage:" "${merge}"

finish_tests
