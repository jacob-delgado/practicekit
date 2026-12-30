#!/usr/bin/env bash
#
# Refuse a published release unless GitHub has locked it (an immutable
# release: its assets and tag can't change) and its assets are, byte for
# byte, the ones the run built.
#
# release.yml runs this right after `gh release create`, before the
# appcast offers the release to anyone. The lock comes from the
# repository's "Enable release immutability" setting, which a person can
# turn off; the digests GitHub records for each asset prove nothing was
# swapped between the build and the upload.
#
# Usage:
#   gh api repos/<owner>/<repo>/releases/tags/<tag> \
#     | scripts/release/check-locked-release.sh "<sums>"
#
# <sums> is `sha256sum`'s output for the assets the run built: a line per
# file, its SHA-256, two spaces (or a space and `*`) and its bare name.
# The release, as GitHub's API gives it, comes on stdin.
#
# Exit 0 when the release is locked with exactly those assets, 1 when it
# isn't, 2 on a usage error.
set -euo pipefail

# jq runs the jq JQ names, or the first on PATH.
jq() {
  command "${JQ:-jq}" "$@"
}

if (($# != 1)) || [[ -z "$1" ]]; then
  echo "Usage: check-locked-release.sh <sums> < release.json" >&2
  exit 2
fi
readonly sums="$1"

release="$(cat)"
readonly release
# shellcheck disable=SC2310 # jq passes on jq's own status
if ! tag="$(jq -e -r '.tag_name | strings' <<<"${release}" 2>/dev/null)"; then
  echo "check-locked-release: the input isn't a release jq can read (GitHub's releases API gives one)" >&2
  exit 1
fi
readonly tag

# recovery prints what to do about a release this refuses. One published
# unlocked is published again, locked: deleting the release keeps its tag,
# and re-running publish re-runs every job after it, from the files the
# run verified. The lock is read again before that, since deleting a
# release that is locked after all leaves its tag unusable. A locked one can't change, nor can its tag, so assets
# other than the run's mean someone changed it between its upload and
# this check, and the fix is a release of its own.
#   recovery <immutable>
recovery() {
  local offered="Nothing has offered it to anyone yet: the appcast waits for this check."
  if [[ "$1" == true ]]; then
    echo "${tag} is locked with assets this run didn't build, and its tag can't move: ship the fix as the next version. Delete the release (gh release delete ${tag} --yes), so its page offers none of them, and find out how they changed before anything else is released. ${offered}"
  else
    echo "To recover, read the lock again before deleting anything: deleting a release that is in fact locked leaves a tag no release can use again, and spends the version. So re-run this run's check-locked job; only once gh api repos/{owner}/{repo}/releases/tags/${tag} --jq .immutable prints false, turn on Settings → General → Releases → \"Enable release immutability\", delete the release, which keeps its tag (gh release delete ${tag} --yes), and re-run this run's publish job, which publishes it again from the files the run verified, and re-runs the jobs after it. ${offered}"
  fi
}

problems="$(
  jq -r --arg sums "${sums}" --arg tag "${tag}" '
    def built: $sums | split("\n") | map(select(length > 0)
      | capture("^(?<sum>[0-9a-f]{64}) [ *](?<name>[^/]+)$")
        // error("a line of the sums isn'"'"'t a SHA-256 and a name: \(.)"))
      | map({(.name): .sum}) | add // {};
    built as $built
    | (.assets // []) as $assets
    | ($assets | map({(.name): ((.digest // "") | ltrimstr("sha256:"))}) | add // {}) as $published
    | [
        (if .immutable == true then empty
          else "\($tag) is published, but its assets and tag can still change: it isn'"'"'t an immutable release" end),
        ($assets[] | select((.digest // "") | test("^sha256:[0-9a-f]{64}$") | not)
          | "\(.name) has no digest GitHub recorded (sha256:<hex>)"),
        ($published | to_entries[] | select(.value | test("^[0-9a-f]{64}$"))
          | select($built[.key] == null)
          | "\(.key), which this run didn'"'"'t build, is one of its assets"),
        ($published | to_entries[] | select(.value != "" and $built[.key] != null and .value != $built[.key])
          | "\($tag)'"'"'s assets aren'"'"'t the ones this run built: \(.key) is \(.value), built as \($built[.key])"),
        ($built | keys[] | select($published[.] == null) | "\(.) isn'"'"'t one of its assets")
      ]
    | .[]' <<<"${release}"
)"
readonly problems

if [[ -n "${problems}" ]]; then
  while IFS= read -r problem; do
    echo "check-locked-release: ${problem}" >&2
  done <<<"${problems}"
  echo "check-locked-release: $(recovery "$(jq -r '.immutable == true' <<<"${release}")")" >&2
  exit 1
fi

echo "check-locked-release: ${tag} is locked, with the $(grep -c . <<<"${sums}") assets this run built"
