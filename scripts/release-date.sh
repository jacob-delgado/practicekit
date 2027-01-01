#!/usr/bin/env bash
#
# Prints when a GitHub repository's release was published, and the commit
# its tag names now: what the week-long age gate asks of a Swift package
# before it is adopted (CLAUDE.md, *Dependencies and secrets*). It only
# reads. The project's Claude Code settings deny any `gh api` call naming
# releases or tags, so no write slips through as a read; this asks GitHub
# with GET alone, the repository and tag checked first, so nothing passed
# to it becomes a flag.
#
# Only a release's published_at is a date GitHub sets. A tag's own date,
# or its commit's, is its author's to write, so a tag with no release has
# no date to trust: the gate counts from when the version was first seen.
# A release's date dates its tag only while the tag stays put: an
# immutable release's tag can't move, any other's can, so the commit is
# printed beside the date, to compare with Package.resolved's revision.
#
# Usage:
#   scripts/release-date.sh <owner/repo> [tag]
#     prints "<published_at> release <tag> at <commit>, immutable" for the
#     tag's release, or the latest release when no tag is given, and
#     "not immutable" with a warning when the tag could have moved since.
#     Exits 1 when the tag has no release (its date can't be verified),
#     or gh fails, saying why; 2 on arguments it can't use.
#
# Seams: GH replaces gh.
set -euo pipefail

usage() {
  sed -n '/^# Usage:/,/^#$/{/^#$/d;s/^# \{0,1\}//;p;}' "$0" >&2
  exit 2
}

(($# == 1 || $# == 2)) || usage
# GitHub's own characters for an owner and a repository, and a tag that
# can't start like a flag.
[[ "$1" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ && "$1" != -* ]] || usage
[[ $# == 1 || "$2" =~ ^[A-Za-z0-9_.+][A-Za-z0-9_.+/-]*$ ]] || usage
readonly repo="$1" asked_tag="${2:-}"
readonly gh="${GH:-gh}"

errors="$(mktemp)"
readonly errors
trap 'rm -f "${errors}"' EXIT

# get reads one path from GitHub's API, through a jq filter, and prints
# the answer only when there is one: on an error, gh prints GitHub's own
# answer, unfiltered.
#   get <path> <filter>
get() {
  local answer
  answer="$("${gh}" api --method GET "$1" --jq "$2" 2>"${errors}")" || return
  printf '%s\n' "${answer}"
}

# fail says what went wrong, with gh's last words, and exits 1.
#   fail <what went wrong>
fail() {
  echo "release-date: $1: $(tail -n 1 "${errors}")" >&2
  exit 1
}

# main prints the release's date and the commit its tag names.
# shellcheck disable=SC2310 # get's status is the answer to each question
main() {
  local path release published immutable tag object type sha peeled=0
  if [[ -z "${asked_tag}" ]]; then
    path="repos/${repo}/releases/latest"
  else
    path="repos/${repo}/releases/tags/${asked_tag}"
  fi
  if ! release="$(get "${path}" '"\(.published_at) \(.immutable // false) \(.tag_name)"')"; then
    if grep -q "HTTP 404" "${errors}"; then
      echo "release-date: ${repo} has no release${asked_tag:+ of ${asked_tag}}, so its publish date can't be verified: a tag's own date is its author's to write. Count the 7 days from when the version was first seen." >&2
      exit 1
    fi
    fail "couldn't read ${repo}'s release${asked_tag:+ of ${asked_tag}}"
  fi
  read -r published immutable tag <<<"${release}"

  object="$(get "repos/${repo}/git/ref/tags/${tag}" '"\(.object.type) \(.object.sha)"')" \
    || fail "couldn't find the tag ${tag} of ${repo}'s release"
  read -r type sha <<<"${object}"
  # An annotated tag names a tag object, which names the commit.
  while [[ "${type}" == tag ]] && ((peeled < 5)); do
    object="$(get "repos/${repo}/git/tags/${sha}" '"\(.object.type) \(.object.sha)"')" \
      || fail "couldn't read the tag ${tag}"
    read -r type sha <<<"${object}"
    peeled=$((peeled + 1))
  done
  if [[ "${type}" != commit ]]; then
    echo "release-date: the tag ${tag} names a ${type}, not a commit" >&2
    exit 1
  fi

  if [[ "${immutable}" == true ]]; then
    echo "${published} release ${tag} at ${sha}, immutable"
  else
    echo "${published} release ${tag} at ${sha}, not immutable"
    echo "release-date: warning: ${repo}'s release ${tag} isn't immutable, so its tag may have moved since ${published}, which doesn't date ${sha}. Adopt it only if ${sha} is the revision in Package.resolved." >&2
  fi
}

main
