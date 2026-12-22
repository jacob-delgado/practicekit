#!/usr/bin/env bash
#
# Tests for check-journal-versions.sh, in repositories whose main holds a
# record of journal versions: an entry on main keeps its fingerprint and every
# raw value it had, and the entries after main's follow the code.
#
# Usage:
#   scripts/check-journal-versions_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly check="${here}/check-journal-versions.sh"
readonly record="Packages/PracticeKit/Tests/JournalTests/Shape/journal.versions.txt"
readonly changed="its layout changed: raise Journal.schemaVersion"
readonly lost="a stored enum lost or renamed a raw value (Tune.moodValue: wild): raise"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# fingerprint prints a fingerprint of one hex digit, 64 times.
#   fingerprint <digit>
fingerprint() {
  printf '%064d' 0 | tr 0 "$1"
}

# write_record writes a record into a repository's working tree: a note, then
# each entry, given as "<version> <digit> <raw values>", its fingerprint of
# that one digit and its raw values a tune's moods.
#   write_record <dir> <entry> [entry...]
write_record() {
  local dir="$1" entry version digit values
  shift
  mkdir -p "$(dirname "${dir}/${record}")"
  {
    printf '# Each journal version.\n'
    for entry in "$@"; do
      read -r version digit values <<<"${entry}"
      printf '\nversion %s\nfingerprint %s\nenum Tune.moodValue: %s\n' \
        "${version}" "$(fingerprint "${digit}")" "${values}"
    done
  } >"${dir}/${record}"
}

# commit commits what is staged in a repository.
#   commit <dir> <message>
commit() {
  git -C "$1" -c user.name=Test -c user.email=test@example.com -c commit.gpgsign=false \
    commit -q -m "$2"
}

# commit_record writes the record and commits it.
#   commit_record <dir> <entry> [entry...]
commit_record() {
  write_record "$@"
  git -C "$1" add "${record}"
  commit "$1" "the record"
}

# repo makes a repository whose main, which origin/main names, records the
# entries given, or has no record with none, and prints its path.
#   repo <name> [entry...]
repo() {
  local dir="${workdir}/$1"
  shift
  mkdir -p "${dir}"
  git -C "${dir}" init -q
  printf 'a repository\n' >"${dir}/README"
  git -C "${dir}" add README
  commit "${dir}" "a repository"
  if (($# > 0)); then
    commit_record "${dir}" "$@"
  fi
  git -C "${dir}" update-ref refs/remotes/origin/main HEAD
  printf '%s\n' "${dir}"
}

# expect runs the gate in a repository, against origin/main.
#   expect <pass|fail|status> <name> <text> <dir>
expect() {
  expect_output "$1" "$2" "$3" env JOURNAL_VERSIONS_ROOT="$4" "${check}"
}

on_main=("25 1 calm" "26 a calm, wild")

# A version on main is frozen: its layout, and the raw values it had.
layout="$(repo layout "${on_main[@]}")"
write_record "${layout}" "25 1 calm" "26 b calm, wild"
expect fail "a changed fingerprint at a version on main" \
  "Journal version 26 is on main and ${changed}, put back the entry main has for 26, then run just journal-shape." \
  "${layout}"
expect fail "how to see the entries main has" "git show origin/main:${record}" "${layout}"

removed="$(repo removed "${on_main[@]}")"
write_record "${removed}" "25 1 calm" "26 a calm"
expect fail "a raw value removed at a version on main" \
  "Journal version 26 is on main and ${lost} Journal.schemaVersion, put back the entry main has for 26" \
  "${removed}"

renamed="$(repo renamed "${on_main[@]}")"
write_record "${renamed}" "25 1 calm" "26 a calm, fierce"
expect fail "a raw value renamed at a version on main" "Journal version 26 is on main and ${lost}" \
  "${renamed}"

earlier="$(repo earlier "${on_main[@]}")"
write_record "${earlier}" "25 2 calm" "26 a calm, wild" "27 b calm"
expect fail "an earlier version on main changed, a new one after it" \
  "Journal version 25 is on main and ${changed}" "${earlier}"

gone="$(repo gone "${on_main[@]}")"
write_record "${gone}" "26 a calm, wild"
expect fail "an entry on main gone from the record" \
  "Journal version 25 is on main and its entry is gone: put back the entry main has for 25." \
  "${gone}"

untracked="$(repo untracked "${on_main[@]}")"
git -C "${untracked}" rm -q "${record}"
expect fail "the record gone, while main has one" \
  "${record} isn't tracked, but origin/main has it: put it back." "${untracked}"

# What a version on main may still gain, and the versions after it.
same="$(repo same "${on_main[@]}")"
expect pass "the record as main has it" \
  "Journal versions on origin/main keep their entries: 2 compared." "${same}"

added="$(repo added "${on_main[@]}")"
write_record "${added}" "25 1 calm" "26 a calm, wild, sad"
expect pass "a raw value added at a version on main" "" "${added}"

appended="$(repo appended "${on_main[@]}")"
write_record "${appended}" "${on_main[@]}" "27 b calm"
expect pass "a new version appended" "" "${appended}"

rewritten="$(repo rewritten "${on_main[@]}")"
commit_record "${rewritten}" "${on_main[@]}" "27 b calm"
write_record "${rewritten}" "${on_main[@]}" "27 c calm, sad"
expect pass "the newest entry, not on main, rewritten" "" "${rewritten}"

first="$(repo first)"
write_record "${first}" "26 a calm, wild"
git -C "${first}" add "${record}"
expect pass "main with no record yet" \
  "origin/main records no journal versions yet, so none is on main to keep." "${first}"

# The main compared with: JOURNAL_VERSIONS_BASE, as CI names a pull request's
# base, else origin/main; a base git can't read fails.
based="$(repo based "${on_main[@]}")"
commit_record "${based}" "25 1 calm" "26 b calm, wild"
git -C "${based}" update-ref refs/remotes/origin/main HEAD
expect_output fail "the base named, compared with" "Journal version 26 is on main and ${changed}" \
  env JOURNAL_VERSIONS_ROOT="${based}" JOURNAL_VERSIONS_BASE="HEAD^1" "${check}"
expect_output 2 "a base git can't read" \
  "git can't read origin/elsewhere, the main to compare with: fetch it, or name it in JOURNAL_VERSIONS_BASE." \
  env JOURNAL_VERSIONS_ROOT="${same}" JOURNAL_VERSIONS_BASE="origin/elsewhere" "${check}"

# A record the gate can't read, on the branch or on main.
unreadable="$(repo unreadable "${on_main[@]}")"
printf '# Each journal version.\n\nversion 25\nfingerprint\n' >"${unreadable}/${record}"
expect 2 "a line of the record it can't read" "Line 4 of ${record} can't be read." "${unreadable}"
unread_main="$(repo unread-main "${on_main[@]}")"
printf '# Each journal version.\n\nversion 25\nfingerprint\n' >"${unread_main}/${record}"
git -C "${unread_main}" add "${record}"
commit "${unread_main}" "a record it can't read"
git -C "${unread_main}" update-ref refs/remotes/origin/main HEAD
write_record "${unread_main}" "${on_main[@]}"
expect 2 "a line of main's record it can't read" \
  "Line 4 of origin/main:${record} can't be read." "${unread_main}"

expect_exit 2 "an argument it doesn't take" env JOURNAL_VERSIONS_ROOT="${same}" "${check}" --base

finish_tests
