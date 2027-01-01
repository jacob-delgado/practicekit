#!/usr/bin/env bash
#
# Dates a GitHub repository's release for the week-long age gate a Swift
# package passes before it is adopted (CLAUDE.md, *Dependencies and
# secrets*), and prints the commit its tag names now. It only reads. The
# project's Claude Code settings deny any `gh api` call naming releases
# or tags, so no write slips through as a read; this asks GitHub with GET
# alone, the repository and tag checked first, so nothing passed to it
# becomes a flag.
#
# Only an immutable release's published_at dates its commit: GitHub sets
# it, and the release's tag can't move. Any other release's tag can move
# to a new commit behind the old date, and a tag's own date, or its
# commit's, is its author's to write. Those fail, printing the commit:
# the 7 days then count from when this project first saw that commit.
#
# Usage:
#   scripts/release-date.sh <owner/repo> [tag]
#     prints "<published_at> release <tag> at <commit>, immutable" for
#     the tag's release, or the latest release when no tag is given.
#     Exits 3 when the date can't be verified, printing what there is:
#     "<published_at> release <tag> at <commit>, not immutable", or
#     "tag <tag> at <commit>, no release"; 1 when there is no release or
#     tag, or gh fails, saying why; 2 on arguments it can't use.
#
# Seams: GH replaces gh.
set -euo pipefail

usage() {
  sed -n '/^# Usage:/,/^#$/{/^#$/d;s/^# \{0,1\}//;p;}' "$0" >&2
  exit 2
}

(($# == 1 || $# == 2)) || usage
# GitHub's own characters for an owner and a repository, and a tag that
# can't start like a flag; neither may hold "..", which would climb out
# of the path asked for (git refuses it in a tag too).
[[ "$1" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ && "$1" != -* && "$1" != *..* ]] || usage
[[ $# == 1 || ("$2" =~ ^[A-Za-z0-9_.+][A-Za-z0-9_.+/-]*$ && "$2" != *..*) ]] || usage
readonly repo="$1" asked_tag="${2:-}"
readonly gh="${GH:-gh}"
readonly unverified=3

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

# unverifiable says why a date can't count, and where the 7 days count
# from instead, and exits 3.
#   unverifiable <why the date can't be verified> <commit>
unverifiable() {
  echo "release-date: $1. Count the 7 days from when this project first saw $2: for a bump, when its pull request first showed that commit." >&2
  exit "${unverified}"
}

# commit_of prints the commit a tag names, peeling an annotated tag. It
# fails saying <what is missing> when GitHub has no such tag, and that
# it couldn't read the tag when gh fails otherwise.
#   commit_of <tag> <what is missing>
# shellcheck disable=SC2310 # get's status is the answer to each question
commit_of() {
  local object type sha peeled=0
  if ! object="$(get "repos/${repo}/git/ref/tags/$1" '"\(.object.type) \(.object.sha)"')"; then
    grep -q "HTTP 404" "${errors}" || fail "couldn't read ${repo}'s tag $1"
    fail "$2"
  fi
  read -r type sha <<<"${object}"
  # An annotated tag names a tag object, which names the commit.
  while [[ "${type}" == tag ]] && ((peeled < 5)); do
    object="$(get "repos/${repo}/git/tags/${sha}" '"\(.object.type) \(.object.sha)"')" \
      || fail "couldn't read the tag $1"
    read -r type sha <<<"${object}"
    peeled=$((peeled + 1))
  done
  if [[ "${type}" != commit ]]; then
    echo "release-date: the tag $1 names a ${type}, not a commit" >&2
    exit 1
  fi
  echo "${sha}"
}

# main prints the release's date and the commit its tag names.
# shellcheck disable=SC2310 # get's status is the answer to each question
main() {
  local path release published immutable tag sha
  if [[ -z "${asked_tag}" ]]; then
    path="repos/${repo}/releases/latest"
  else
    path="repos/${repo}/releases/tags/${asked_tag}"
  fi
  if ! release="$(get "${path}" '"\(.published_at) \(.immutable // false) \(.tag_name)"')"; then
    grep -q "HTTP 404" "${errors}" \
      || fail "couldn't read ${repo}'s release${asked_tag:+ of ${asked_tag}}"
    if [[ -z "${asked_tag}" ]]; then
      echo "release-date: ${repo} has no latest release; name the tag" >&2
      exit 1
    fi
    sha="$(commit_of "${asked_tag}" "${repo} has no release or tag ${asked_tag}")"
    echo "tag ${asked_tag} at ${sha}, no release"
    unverifiable "${repo}'s tag ${asked_tag} has no release, so its date can't be verified" "${sha}"
  fi
  read -r published immutable tag <<<"${release}"

  sha="$(commit_of "${tag}" "couldn't find the tag ${tag} of ${repo}'s release")"
  if [[ "${immutable}" != true ]]; then
    echo "${published} release ${tag} at ${sha}, not immutable"
    unverifiable "${repo}'s release ${tag} isn't immutable, so its tag can move and its date can't be verified" "${sha}"
  fi
  echo "${published} release ${tag} at ${sha}, immutable"
}

main
