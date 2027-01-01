#!/usr/bin/env bash
#
# Tests for release-date.sh, with a stand-in for gh that answers each path
# from a file, through the script's own --jq filter, and records every
# call: an immutable release and the commit its tag names (peeled when
# annotated), the latest release, a release that isn't immutable and a
# tag with no release (neither dated), no release or tag at all, gh
# failing for another reason, arguments that could become a flag, and
# that every call is a GET.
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

readonly immutable='{"published_at": "2026-12-20T10:00:00Z", "tag_name": "2.7.0", "immutable": true}'
readonly mutable='{"published_at": "2026-12-20T10:00:00Z", "tag_name": "2.7.0", "immutable": false}'
readonly lightweight='{"object": {"type": "commit", "sha": "c0ffee"}}'
readonly annotated='{"object": {"type": "tag", "sha": "7a9"}}'
readonly tag_object='{"object": {"type": "commit", "sha": "feed42"}}'

readonly dating=(env GH="${fake_gh}" ANSWERS="${answers}" "${script}")

# prints_only <line> <command>... runs the command, and ends as it did
# if it printed the line and nothing else on stdout, else with 99.
prints_only() {
  local want="$1" got status=0
  shift
  got="$("$@")" || status=$?
  echo "${got}"
  [[ "${got}" == "${want}" ]] || return 99
  return "${status}"
}

given release="${immutable}" ref="${lightweight}"
expect_exit pass "an immutable release gives its date and its tag's commit, alone" \
  prints_only "2026-12-20T10:00:00Z release 2.7.0 at c0ffee, immutable" \
  "${dating[@]}" sparkle-project/Sparkle 2.7.0

given release="${immutable}" ref="${annotated}" tag="${tag_object}"
expect_output pass "an annotated tag is peeled to its commit" \
  "2026-12-20T10:00:00Z release 2.7.0 at feed42, immutable" \
  "${dating[@]}" sparkle-project/Sparkle 2.7.0

given release="${mutable}" ref="${lightweight}"
expect_exit 3 "a release that isn't immutable prints its date and commit, and isn't dated" \
  prints_only "2026-12-20T10:00:00Z release 2.7.0 at c0ffee, not immutable" \
  "${dating[@]}" sparkle-project/Sparkle 2.7.0
expect_output 3 "a release that isn't immutable says where the 7 days count from" \
  "isn't immutable, so its tag can move and its date can't be verified. Count the 7 days from when this project first saw c0ffee" \
  "${dating[@]}" sparkle-project/Sparkle 2.7.0
given release='{"published_at": "2026-12-20T10:00:00Z", "tag_name": "2.7.0"}' ref="${lightweight}"
expect_output 3 "a release that doesn't say it's immutable is taken as not" \
  "release 2.7.0 at c0ffee, not immutable" "${dating[@]}" sparkle-project/Sparkle 2.7.0

given latest='{"published_at": "2026-12-21T09:00:00Z", "tag_name": "2.7.1", "immutable": true}' \
  ref="${lightweight}"
expect_output pass "no tag gives the latest release" \
  "2026-12-21T09:00:00Z release 2.7.1 at c0ffee, immutable" \
  "${dating[@]}" sparkle-project/Sparkle

given ref="${annotated}" tag='{"object": {"type": "commit", "sha": "feed42"}, "tagger": {"date": "2026-01-01T00:00:00Z"}}'
expect_exit 3 "a tag with no release prints its commit, not its author's date" \
  prints_only "tag 1.2.3 at feed42, no release" "${dating[@]}" apple/swift-syntax 1.2.3
expect_output 3 "a tag with no release says where the 7 days count from" \
  "apple/swift-syntax's tag 1.2.3 has no release, so its date can't be verified. Count the 7 days from when this project first saw feed42" \
  "${dating[@]}" apple/swift-syntax 1.2.3

given
expect_output 1 "no release or tag fails, saying so" \
  "apple/swift-syntax has no release or tag 1.2.3: gh: Not Found (HTTP 404)" \
  "${dating[@]}" apple/swift-syntax 1.2.3
expect_output 1 "no latest release fails, asking for a tag" \
  "apple/swift-syntax has no latest release; name the tag" "${dating[@]}" apple/swift-syntax

given ref='!gh-fails'
expect_output 1 "gh failing on the tag is said, not taken for no tag" \
  "couldn't read apple/swift-syntax's tag 1.2.3: error connecting" \
  "${dating[@]}" apple/swift-syntax 1.2.3

given release='!gh-fails' ref="${lightweight}"
expect_output 1 "gh failing on the release is said, not taken for no release" \
  "couldn't read apple/swift-syntax's release of 1.2.3: error connecting" \
  "${dating[@]}" apple/swift-syntax 1.2.3

given release="${immutable}"
expect_output 1 "a release whose tag is gone fails" \
  "couldn't find the tag 2.7.0 of sparkle-project/Sparkle's release" \
  "${dating[@]}" sparkle-project/Sparkle 2.7.0

# only_gets runs the script and fails unless every call was a GET.
only_gets() {
  "$@"
  if grep -v -- '^api --method GET ' "${answers}/calls"; then
    echo "asked gh something other than a GET"
    return 99
  fi
}
given release="${immutable}" ref="${annotated}" tag="${tag_object}"
expect_exit pass "every question is a GET" only_gets "${dating[@]}" apple/swift-syntax 2.7.0

given
expect_output 2 "a repository that could be a flag prints the usage" "Usage:" \
  "${dating[@]}" -X/POST
expect_output 2 "a tag that starts like a flag prints the usage" "Usage:" \
  "${dating[@]}" apple/swift-syntax -XPOST
expect_output 2 "a tag that climbs out of the tags path prints the usage" "Usage:" \
  "${dating[@]}" apple/swift-syntax ../../../actions/runs
expect_output 2 "a repository that climbs out of its path prints the usage" "Usage:" \
  "${dating[@]}" ../..
expect_output 2 "a tag with a space prints the usage" "Usage:" \
  "${dating[@]}" apple/swift-syntax "1.2.3 --method"
expect_output 2 "no arguments print the usage" "Usage:" "${script}"

finish_tests
