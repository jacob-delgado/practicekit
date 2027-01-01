#!/usr/bin/env bash
#
# Prints when a GitHub repository's release, or its tag, was published:
# what the week-long age gate asks of a Swift package before it is adopted
# (CLAUDE.md, *Dependencies and secrets*). It only reads. The project's
# Claude Code settings deny any `gh api` call naming releases or tags, so
# no write slips through as a read; this asks GitHub with GET alone, the
# repository and tag checked first, so nothing passed to it becomes a flag.
#
# Usage:
#   scripts/release-date.sh <owner/repo> [tag]
#     prints "<date> release <tag>" for the tag's release, or for the
#     latest release when no tag is given; for a tag with no release,
#     "<date> tag <tag>, no release", the tag's own date if it is
#     annotated, else its commit's. Exits 1 when there is neither, or gh
#     fails, saying why; 2 on arguments it can't use.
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
readonly repo="$1" tag="${2:-}"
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

# fail says what gh said, and exits 1.
#   fail <what was asked>
fail() {
  echo "release-date: $1: $(tail -n 1 "${errors}")" >&2
  exit 1
}

# main prints the release's date, or the tag's.
# shellcheck disable=SC2310 # get's status is the answer to each question
main() {
  local object type sha date
  if [[ -z "${tag}" ]]; then
    get "repos/${repo}/releases/latest" '"\(.published_at) release \(.tag_name)"' \
      || fail "no latest release of ${repo}"
    return
  fi

  if get "repos/${repo}/releases/tags/${tag}" '"\(.published_at) release \(.tag_name)"'; then
    return
  fi
  # Only a release that isn't there sends it to the tag: gh failing for
  # another reason would make a tag's date pass for the release's.
  grep -q "HTTP 404" "${errors}" || fail "couldn't read ${repo}'s release ${tag}"

  object="$(get "repos/${repo}/git/ref/tags/${tag}" '"\(.object.type) \(.object.sha)"')" \
    || fail "${repo} has no release or tag ${tag}"
  read -r type sha <<<"${object}"
  case "${type}" in
    tag) date="$(get "repos/${repo}/git/tags/${sha}" .tagger.date)" \
      || fail "couldn't read tag ${tag}" ;;
    commit) date="$(get "repos/${repo}/git/commits/${sha}" .committer.date)" \
      || fail "couldn't read tag ${tag}'s commit" ;;
    *)
      echo "release-date: tag ${tag} names a ${type}, not a commit" >&2
      exit 1
      ;;
  esac
  echo "${date} tag ${tag}, no release"
}

main
