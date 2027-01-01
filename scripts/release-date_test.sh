#!/usr/bin/env bash
#
# Tests for release-date.sh, with a stand-in for gh that answers each path
# from a file, through the script's own --jq filter, and records every
# call: a tag's release, the latest release, a tag with no release
# (annotated or not), neither, gh failing for another reason, arguments
# that could become a flag, and that every call is a GET.
#
# Usage:
#   scripts/release-date_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/release-date.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

readonly answers="${workdir}/answers"

# The stand-in for gh. A path answers from the file its kind names in
# ${answers}; with none, as gh does: GitHub's answer on stdout, whatever
# the filter, and "Not Found (HTTP 404)". An answer of !gh-fails fails as
# gh does when it can't reach GitHub.
fake_gh="${workdir}/gh"
cat >"${fake_gh}" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
echo "$*" >>"${ANSWERS}/calls"
filter=.
previous=""
for arg in "$@"; do
  case "${previous}" in --jq) filter="${arg}" ;; esac
  previous="${arg}"
done
case "$*" in
  *releases/latest*) kind=latest ;;
  *releases/tags/*) kind=release ;;
  *git/ref/tags/*) kind=ref ;;
  *git/tags/*) kind=tag ;;
  *git/commits/*) kind=commit ;;
  *) echo "fake gh: unexpected: $*" >&2; exit 64 ;;
esac
if [[ ! -e "${ANSWERS}/${kind}" ]]; then
  printf '%s' '{"message":"Not Found","status":"404"}'
  echo "gh: Not Found (HTTP 404)" >&2
  exit 1
fi
if [[ "$(cat "${ANSWERS}/${kind}")" == '!gh-fails' ]]; then
  echo "error connecting to api.github.com" >&2
  exit 1
fi
jq -r "${filter}" "${ANSWERS}/${kind}"
EOF
chmod +x "${fake_gh}"
readonly fake_gh

# given <kind>=<json>... sets the answers, every other path not found.
given() {
  local pair
  rm -rf "${answers}"
  mkdir -p "${answers}"
  for pair in "$@"; do
    printf '%s\n' "${pair#*=}" >"${answers}/${pair%%=*}"
  done
}

readonly dating=(env GH="${fake_gh}" ANSWERS="${answers}" "${script}")

given release='{"published_at": "2026-12-20T10:00:00Z", "tag_name": "2.7.0"}'
expect_output pass "a tag's release gives its date" \
  "2026-12-20T10:00:00Z release 2.7.0" "${dating[@]}" sparkle-project/Sparkle 2.7.0

given latest='{"published_at": "2026-12-21T09:00:00Z", "tag_name": "2.7.1"}'
expect_output pass "no tag gives the latest release's date" \
  "2026-12-21T09:00:00Z release 2.7.1" "${dating[@]}" sparkle-project/Sparkle

given ref='{"object": {"type": "tag", "sha": "t1"}}' \
  tag='{"tagger": {"date": "2026-12-19T08:00:00Z"}}'
expect_output pass "an annotated tag with no release gives the tag's date" \
  "2026-12-19T08:00:00Z tag 1.2.3, no release" "${dating[@]}" apple/swift-syntax 1.2.3

given ref='{"object": {"type": "commit", "sha": "c1"}}' \
  commit='{"committer": {"date": "2026-12-18T07:00:00Z"}}'
expect_output pass "a lightweight tag with no release gives its commit's date" \
  "2026-12-18T07:00:00Z tag 1.2.3, no release" "${dating[@]}" apple/swift-syntax 1.2.3

# prints_only <line> <command>... fails unless the command printed the
# line and nothing else on stdout.
prints_only() {
  local want="$1" got
  shift
  got="$("$@")"
  echo "${got}"
  [[ "${got}" == "${want}" ]]
}
expect_exit pass "a tag with no release prints its date alone, not GitHub's answer" \
  prints_only "2026-12-18T07:00:00Z tag 1.2.3, no release" "${dating[@]}" apple/swift-syntax 1.2.3

given
expect_output 1 "neither a release nor a tag says so" \
  "apple/swift-syntax has no release or tag 9.9.9: gh: Not Found (HTTP 404)" \
  "${dating[@]}" apple/swift-syntax 9.9.9

given release='!gh-fails' ref='{"object": {"type": "commit", "sha": "c1"}}' \
  commit='{"committer": {"date": "2026-12-18T07:00:00Z"}}'
expect_output 1 "gh failing on the release isn't taken for no release" \
  "couldn't read apple/swift-syntax's release 1.2.3: error connecting" \
  "${dating[@]}" apple/swift-syntax 1.2.3

# only_gets runs the script and fails unless every call was a GET.
only_gets() {
  "$@"
  if grep -v -- '^api --method GET ' "${answers}/calls"; then
    echo "asked gh something other than a GET"
    return 99
  fi
}
given ref='{"object": {"type": "tag", "sha": "t1"}}' \
  tag='{"tagger": {"date": "2026-12-19T08:00:00Z"}}'
expect_exit pass "every question is a GET" only_gets "${dating[@]}" apple/swift-syntax 1.2.3

given
expect_output 2 "a repository that could be a flag prints the usage" "Usage:" \
  "${dating[@]}" -X/POST
expect_output 2 "a tag that starts like a flag prints the usage" "Usage:" \
  "${dating[@]}" apple/swift-syntax -XPOST
expect_output 2 "a tag with a space prints the usage" "Usage:" \
  "${dating[@]}" apple/swift-syntax "1.2.3 --method"
expect_output 2 "no arguments print the usage" "Usage:" "${script}"

finish_tests
