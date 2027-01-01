#!/usr/bin/env bash
#
# Tests for merge-when-green.sh, with a stand-in for gh that answers each
# kind of question in JSON from numbered files, one a look, the last
# repeated, and applies the script's own -q filter with jq: a green pull
# request merged; one merged or closed already; the release pull request,
# one into another branch and a stack's bottom, refused; a moved head; a
# failed job; a cancelled run's red checks; a UI part left to its rerun;
# a pending check, an older run's green gate and a newest run not yet
# green, waited for; the questions a look asks; a branch behind main; a
# red nightly run, found and not found; and gh failing for a moment.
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
# ${answers}/<kind>.<n> for its nth asking, or its last one, through the
# question's -q filter; an answer of !gh-fails fails as gh does when it
# can't reach GitHub. A merge writes what it was asked into
# ${answers}/merged. Every call is counted in ${answers}/calls.
fake_gh="${workdir}/gh"
cat >"${fake_gh}" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
echo "$*" >>"${ANSWERS}/calls"
filter=.
previous=""
for arg in "$@"; do
  case "${previous}" in -q | --jq) filter="${arg}" ;; esac
  previous="${arg}"
done
case "$*" in
  "pr view"*) kind=pr ;;
  "pr checks"*) kind=checks ;;
  # Only the pull requests based on this one's head branch, as the
  # pull request the tests view names it, are its stack.
  "pr list --base fix/tempo "*) kind=stacked ;;
  "run list"*"--commit"*) kind=runs ;;
  "api repos/{owner}/{repo}/actions/workflows/ci.yml"*) kind=workflow ;;
  "api repos/{owner}/{repo}/compare/main..."*) kind=behind ;;
  "run list"*schedule*"--status completed"*) kind=nightly ;;
  # A nightly run still going, which only a list of every status holds.
  "run list"*schedule*) echo " 93"; exit 0 ;;
  "pr merge"*) echo "$*" >"${ANSWERS}/merged"; exit 0 ;;
  *) echo "fake gh: unexpected: $*" >&2; exit 64 ;;
esac
count_file="${ANSWERS}/${kind}.count"
count="$(cat "${count_file}" 2>/dev/null || echo 0)"
count=$((count + 1))
echo "${count}" >"${count_file}"
while (( count > 1 )) && [[ ! -e "${ANSWERS}/${kind}.${count}" ]]; do
  count=$((count - 1))
done
answer_file="${ANSWERS}/${kind}.$(( count > 0 ? count : 1 ))"
if [[ "$(cat "${answer_file}")" == '!gh-fails' ]]; then
  echo "error connecting to api.github.com" >&2
  exit 1
fi
jq -r "${filter}" "${answer_file}"
EOF
chmod +x "${fake_gh}"
readonly fake_gh

# answer <kind> <json>... sets the answers to one kind of question, the
# first for the first asking, and so on.
answer() {
  local kind="$1" n=0 text
  shift
  rm -f "${answers}/${kind}".*
  for text in "$@"; do
    n=$((n + 1))
    printf '%s\n' "${text}" >"${answers}/${kind}.${n}"
  done
}

# pull_request <jq update>... answers the pull request's view: open at
# ${sha}, from a fix branch into main, with no label, changed by each
# update, such as '.state = "CLOSED"'.
pull_request() {
  local json update
  json="$(jq -n -c --arg sha "${sha}" \
    '{state: "OPEN", headRefOid: $sha, headRefName: "fix/tempo", baseRefName: "main", labels: []}')"
  for update in "$@"; do
    json="$(jq -c "${update}" <<<"${json}")"
  done
  answer pr "${json}"
}

# checks <look>... answers the pull request's checks, a look each, each
# line of a look "<bucket><tab><name><tab><run id>".
checks() {
  local look n=0
  rm -f "${answers}/checks".*
  for look in "$@"; do
    n=$((n + 1))
    jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t")
      | {bucket: .[0], name: .[1], link: "https://example.com/actions/runs/\(.[2])/job/1"})' \
      <<<"${look}" >"${answers}/checks.${n}"
  done
}

# runs <look>... answers the runs of the commit, newest first, a look each,
# each line of a look "<run id> <status> <conclusion> <ci|other>", where
# ci is ci.yml (workflow 100) and a conclusion of - is none yet.
runs() {
  local look n=0
  rm -f "${answers}/runs".*
  for look in "$@"; do
    n=$((n + 1))
    jq -R -s -c 'split("\n") | map(select(length > 0) | split(" ")
      | {databaseId: (.[0] | tonumber), status: .[1],
         conclusion: (if .[2] == "-" then "" else .[2] end),
         workflowDatabaseId: (if .[3] == "ci" then 100 else 200 end)})' \
      <<<"${look}" >"${answers}/runs.${n}"
  done
}

# green sets a pull request that may merge: open at ${sha}, no open pull
# request based on it, a green gate in run 7, current with main, and a
# green nightly run.
green() {
  rm -rf "${answers}"
  mkdir -p "${answers}"
  pull_request
  answer stacked '[]'
  checks $'pass\tci-gate\t7\npass\tlint\t7'
  runs '7 completed success ci'
  answer workflow '{"id": 100}'
  answer behind '{"behind_by": 0}'
  answer nightly '[{"conclusion": "success", "databaseId": 90}]'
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
pull_request '.state = "MERGED"'
expect_output pass "a pull request merged already has nothing to merge" \
  "#12 is MERGED; nothing to merge" not_merged "${merging[@]}"

green
pull_request '.state = "CLOSED"'
expect_output 1 "a pull request closed without merging fails" \
  "#12 was closed without merging" not_merged "${merging[@]}"

green
pull_request '.headRefName = "release-please--branches--main"'
expect_output 1 "release-please's pull request is the maintainer's to merge" \
  "#12 is the release pull request; the maintainer merges it" not_merged "${merging[@]}"

green
pull_request '.labels = [{"name": "area: release"}, {"name": "autorelease: pending"}]'
expect_output 1 "a pull request labeled for release is the maintainer's to merge" \
  "#12 is the release pull request; the maintainer merges it" not_merged "${merging[@]}"

green
pull_request '.baseRefName = "fix/tempo-base"'
expect_output 1 "a stacked pull request isn't merged into its parent branch" \
  "#12 merges into fix/tempo-base, not main" not_merged "${merging[@]}"

green
answer stacked '[{"number": 13}, {"number": 14}]'
expect_output 1 "a stack's bottom, though into main, doesn't merge alone" \
  "#12 is the base of #13, #14; a stack lands whole" not_merged "${merging[@]}"

green
pull_request '.headRefOid = "def"'
expect_output 1 "a head that moved isn't merged" "head moved to def" \
  not_merged "${merging[@]}"

green
checks $'fail\tci-gate\t7\nfail\tlint\t7'
runs '7 completed failure ci'
expect_output 1 "a failed job stops the wait" "failed: lint" \
  not_merged "${merging[@]}"

green
checks $'fail\tDependency review\t6\npass\tci-gate\t7\npass\tlint\t7'
runs $'7 completed success ci\n6 completed cancelled other'
expect_output pass "a cancelled run's red checks are passed over" "merged #12" \
  merged_as_asked "${merging[@]}"

green
checks $'fail\tci-gate\t7\nfail\tUI tests (2)\t7'
runs '7 completed failure ci'
expect_output 1 "a failed UI part waits for its rerun, then the wait runs out" \
  "stopped waiting for ci-gate after 3 looks" not_merged "${merging[@]}"

green
checks $'pending\tci-gate\t7' $'pass\tci-gate\t7'
runs '7 in_progress - ci' '7 completed success ci'
expect_output pass "a pending gate is waited for" "merged #12" \
  merged_as_asked "${merging[@]}"

green
checks $'pass\tci-gate\t7\npending\tScope\t8\npending\tLint, unit tests and coverage\t8'
runs $'8 in_progress - ci\n7 completed success ci'
expect_output 1 "an older run's green gate doesn't merge while a newer run goes" \
  "stopped waiting for ci-gate after 3 looks" not_merged "${merging[@]}"

green
runs '7 queued - ci'
expect_output 1 "a newest run queued again, its old green gate showing, is waited for" \
  "stopped waiting for ci-gate after 3 looks" not_merged "${merging[@]}"

green
checks $'pass\tci-gate\t7\npending\tDependency review\t9'
runs $'9 in_progress - other\n7 completed success ci'
expect_output 1 "another workflow's pending check holds the merge" \
  "stopped waiting for ci-gate after 3 looks" not_merged "${merging[@]}"

green
checks $'fail\tci-gate\t7\nfail\tlint\t7\npass\tci-gate\t8\npass\tlint\t8'
runs $'8 completed success ci\n7 completed failure ci'
expect_output pass "the newest run decides, not an older red one" "merged #12" \
  merged_as_asked "${merging[@]}"

# few_calls_a_look runs the script for its three looks and fails if it
# asked gh more than four questions a look, and ci.yml's id once.
few_calls_a_look() {
  local calls
  "$@" || true
  calls="$(wc -l <"${answers}/calls")"
  echo "${calls} calls in 3 looks"
  ((calls <= 13))
}
green
checks "$(printf 'pass\tcheck %s\t7\n' 1 2 3 4 5 6 7 8)"$'\npending\tci-gate\t7\npass\tAnalyze (actions)\t9'
runs $'9 completed success other\n7 in_progress - ci'
expect_exit pass "a look asks gh a few questions, not one a check" \
  few_calls_a_look "${merging[@]}"

green
answer behind '{"behind_by": 3}'
expect_output 1 "a branch behind main isn't merged" "behind main by 3" \
  not_merged "${merging[@]}"

green
expect_output pass "a nightly run still going doesn't hold it; the last finished one decides" \
  "merged #12" "${merging[@]}"

green
answer nightly '[{"conclusion": "failure", "databaseId": 91}]'
expect_output 1 "a red nightly run holds the merge" \
  "the last nightly run on main isn't green (failure 91)" not_merged "${merging[@]}"

# cause_fixed runs the script naming the red nightly run as fixed.
cause_fixed() {
  NIGHTLY_CAUSE_FIXED="$1" merged_as_asked "${merging[@]}"
}
green
answer nightly '[{"conclusion": "failure", "databaseId": 91}]'
expect_output pass "a red nightly run whose cause is fixed on main doesn't hold it" \
  "its cause fixed on main" cause_fixed 91
green
answer nightly '[{"conclusion": "failure", "databaseId": 92}]'
expect_output fail "a newer red nightly run than the one fixed holds it" \
  "isn't green (failure 92)" cause_fixed 91
green
answer nightly '[{"conclusion": "failure", "databaseId": 191}]'
expect_output fail "a red run whose id ends in the fixed one's still holds it" \
  "isn't green (failure 191)" cause_fixed 91

green
answer pr '!gh-fails' "$(cat "${answers}/pr.1")"
expect_output pass "gh failing for a moment on the pull request is looked at again" \
  "merged #12" merged_as_asked "${merging[@]}"

green
answer behind '!gh-fails' '{"behind_by": 0}'
expect_output pass "gh failing for a moment on how far behind main is looks again" \
  "merged #12" merged_as_asked "${merging[@]}"

green
answer nightly '!gh-fails' '[{"conclusion": "success", "databaseId": 90}]'
expect_output pass "gh failing for a moment on the nightly run looks again" \
  "merged #12" merged_as_asked "${merging[@]}"

green
answer stacked '!gh-fails' '[{"number": 13}]'
expect_output 1 "gh failing for a moment on what's based on it looks again" \
  "#12 is the base of #13" not_merged "${merging[@]}"

green
answer runs '!gh-fails' "$(cat "${answers}/runs.1")"
expect_output pass "gh failing for a moment on the commit's runs looks again" \
  "merged #12" merged_as_asked "${merging[@]}"

expect_output 2 "a commit that isn't a full SHA prints the usage" "Usage:" \
  env GH="${fake_gh}" "${merge}" 12 main
expect_output 2 "no arguments print the usage" "Usage:" "${merge}"

finish_tests
