#!/usr/bin/env bash
#
# Tests for write-lint-file-list.sh, on a repository of its own.
#
# Usage:
#   scripts/write-lint-file-list_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/write-lint-file-list.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# repository makes a git repository holding the script, a tracked Swift
# file, one new, spike and vendored ones, and one git ignores, and prints
# its root.
#   repository <name>
repository() {
  local root="${workdir}/$1"
  mkdir -p "${root}/scripts" "${root}/App" "${root}/spikes/a" "${root}/Lib/ThirdParty" "${root}/tmp"
  cp "${script}" "${root}/scripts/"
  printf 'tmp/\n' >"${root}/.gitignore"
  for file in App/Tracked.swift spikes/a/Spike.swift Lib/ThirdParty/Vendored.swift; do
    printf 'let x = 1\n' >"${root}/${file}"
  done
  printf 'notes\n' >"${root}/App/Notes.md"
  git -C "${root}" init --quiet
  git -C "${root}" add .
  printf 'let y = 2\n' >"${root}/App/New.swift"
  printf 'let z = 3\n' >"${root}/tmp/Scratch.swift"
  printf '%s\n' "${root}"
}

# listed runs the script in a repository and prints the list it wrote.
#   listed <root>
listed() {
  "$1/scripts/write-lint-file-list.sh" "$1/derived/objroot/lint.xcfilelist"
  cat "$1/derived/objroot/lint.xcfilelist"
}

root="$(repository lists)"
# shellcheck disable=SC2016 # Xcode's $(SRCROOT), written as it is
expect_output pass "lists the tracked and new Swift files, in a folder it makes" \
  '$(SRCROOT)/App/New.swift
$(SRCROOT)/App/Tracked.swift' listed "${root}"
for left_out in spikes ThirdParty Scratch Notes; do
  count_case
  if grep -q "${left_out}" "${root}/derived/objroot/lint.xcfilelist"; then
    fail_case "leaves out ${left_out}" "listed: $(cat "${root}/derived/objroot/lint.xcfilelist")"
  fi
done

root="$(repository deleted)"
rm "${root}/App/Tracked.swift"
# shellcheck disable=SC2016 # Xcode's $(SRCROOT), written as it is
expect_output pass "leaves out a file deleted but still in git's index" \
  '$(SRCROOT)/App/New.swift' listed "${root}"
count_case
if grep -q Tracked "${root}/derived/objroot/lint.xcfilelist"; then
  fail_case "leaves out a deleted file" "listed: $(cat "${root}/derived/objroot/lint.xcfilelist")"
fi

root="$(repository unchanged)"
listed "${root}" >/dev/null
touch -t 202601010000 "${root}/derived/objroot/lint.xcfilelist" "${root}/then"
expect_exit pass "writes the list again" listed "${root}"
count_case
if [[ "${root}/derived/objroot/lint.xcfilelist" -nt "${root}/then" ]]; then
  fail_case "keeps an unchanged list's time" "the list was replaced"
fi
expect_exit pass "leaves no scratch file beside the list" \
  test "$(find "${root}/derived/objroot" -type f | wc -l | tr -d ' ')" = 1

# A source archive or a Download ZIP has no git: the list is every Swift
# file there but the ones git would leave out, and the build goes on.
root="$(repository archive)"
rm -rf "${root}/.git"
mkdir -p "${root}/Lib/.build/checkouts" "${root}/App/DerivedData"
printf 'let w = 4\n' >"${root}/Lib/.build/checkouts/Built.swift"
printf 'let v = 5\n' >"${root}/App/DerivedData/Derived.swift"
# shellcheck disable=SC2016 # Xcode's $(SRCROOT), written as it is
GIT_CEILING_DIRECTORIES="${workdir}" expect_output pass \
  "lists the Swift files of a copy with no git, less what git would leave out" \
  '$(SRCROOT)/App/New.swift
$(SRCROOT)/App/Tracked.swift' listed "${root}"
for left_out in spikes ThirdParty Scratch Built Derived; do
  count_case
  if grep -q "${left_out}" "${root}/derived/objroot/lint.xcfilelist"; then
    fail_case "leaves out ${left_out} with no git" "listed: $(cat "${root}/derived/objroot/lint.xcfilelist")"
  fi
done

expect_output 2 "wants the list's path" "Usage:" "${script}"

finish_tests
