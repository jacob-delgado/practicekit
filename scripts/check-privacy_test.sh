#!/usr/bin/env bash
#
# Tests for check-privacy.sh, in repositories made for each case. The
# details they plant are spelled in parts, so this file holds none itself.
#
# Usage:
#   scripts/check-privacy_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly check="${here}/check-privacy.sh"
readonly users="/Users"
# As JSONEncoder writes it unless told otherwise: \/Users.
readonly escaped_users="${users//\//\\/}"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# repository_with makes a repository tracking a clean file and one more file
# holding the given text, and prints where it is.
#   repository_with <name> <path> <text>
repository_with() {
  local dir="${workdir}/$1"
  mkdir -p "$(dirname "${dir}/$2")"
  git -C "${dir}" init -q
  printf 'let library = "~/Music/PracticeKit"\n' >"${dir}/Clean.swift"
  printf '%s\n' "$3" >"${dir}/$2"
  git -C "${dir}" add Clean.swift "$2"
  printf '%s\n' "${dir}"
}

# expect runs the gate in a repository and checks its exit and what it said.
#   expect <pass|fail> <name> <text> <dir>
expect() {
  expect_output "$1" "$2" "$3" run_in "$4" "${check}"
}

# What may stay: the fixtures' made-up homes, an empty team and organization,
# and the words of a rule in prose.
allowed="${workdir}/allowed"
mkdir -p "${allowed}/Tests"
git -C "${allowed}" init -q
printf 'let homes = ["%s/me/Music", "%s/sam/Music", "%s/someone/.Trash"]\n' \
  "${users}" "${users}" "${users}" >"${allowed}/Tests/HomeTests.swift"
mkdir -p "${allowed}/App.xcodeproj"
printf '{\n  "targets": [ { "%s": "" } ],\n  "build-settings": { "%s": "" },\n}\n' \
  legacy-team-id DEVELOPMENT_TEAM >"${allowed}/App.xcodeproj/project.xcproj"
printf '%s = "";\n%s = "";\n' DEVELOPMENT_TEAM ORGANIZATIONNAME >"${allowed}/App.pbxproj"
printf 'Set %s: to nothing, and keep out the header saying who created a file.\n' \
  organizationName >"${allowed}/Notes.md"
printf '{"library": "%s\\/me\\/Music"}\n' "${escaped_users}" >"${allowed}/Tests/Library.json"
git -C "${allowed}" add .
expect pass "made-up homes, also JSON-escaped, an empty team and organization, prose" \
  "check-privacy: no personal details in 5 tracked files" "${allowed}"

# A home folder of someone real, from a log or a setting.
expect fail "a home folder's path" \
  "Notes.md:1: a home folder's path (${users}/alex)" \
  "$(repository_with home Notes.md "Built in ${users}/alex/Developer/practicekit")"

# One in a file the app wrote, with JSON's escaped slashes.
expect fail "a home folder's path in JSON with escaped slashes" \
  "Library.json:1: a home folder's path (${users}/alex)" \
  "$(repository_with escaped Library.json "$(printf '{"library": "%s\\/alex\\/Music"}' "${escaped_users}")")"

# A made-up home's name is a whole name, not the start of another.
expect fail "a home whose name starts as a made-up one's" \
  "Notes.md:1: a home folder's path (${users}/meg)" \
  "$(repository_with prefix Notes.md "${users}/meg/Music")"

# The team signing chooses, as Xcode's project formats and an xcconfig
# write it: a build setting, one for a configuration or an SDK alone, and
# the team a target's signing names.
expect fail "a development team in a JSON project" \
  "App.xcodeproj/project.xcproj:1: a development team" \
  "$(repository_with team-xcproj App.xcodeproj/project.xcproj \
    "$(printf '    "%s": "AB12CD34EF",' DEVELOPMENT_TEAM)")"
expect fail "a development team for one configuration" \
  "App.xcodeproj/project.xcproj:1: a development team" \
  "$(repository_with team-config App.xcodeproj/project.xcproj \
    "$(printf '    "%s[config=Release]": "AB12CD34EF",' DEVELOPMENT_TEAM)")"
expect fail "a target's team in a JSON project" \
  "App.xcodeproj/project.xcproj:1: a development team" \
  "$(repository_with team-target App.xcodeproj/project.xcproj \
    "$(printf '      "%s": "AB12CD34EF",' legacy-team-id)")"
expect fail "a development team in a property-list project" \
  "App.xcodeproj/project.pbxproj:1: a development team" \
  "$(repository_with team-pbxproj App.xcodeproj/project.pbxproj \
    "$(printf '%s = AB12CD34EF;' DEVELOPMENT_TEAM)")"
expect fail "a development team in an xcconfig" \
  "Base.xcconfig:1: a development team" \
  "$(repository_with team-xcconfig Base.xcconfig "$(printf '%s=AB12CD34EF' DEVELOPMENT_TEAM)")"
expect fail "a development team for one SDK in an xcconfig" \
  "Base.xcconfig:1: a development team" \
  "$(repository_with team-sdk Base.xcconfig "$(printf '%s[sdk=macosx*] = AB12CD34EF' DEVELOPMENT_TEAM)")"

# The organization a new project asks for, and the File inspector's
# Organization field.
expect fail "an organization name in a JSON project" \
  "App.xcodeproj/project.xcproj:1: an organization's name" \
  "$(repository_with org-xcproj App.xcodeproj/project.xcproj \
    "$(printf '  "%s": "Alex Doe",' organization)")"
expect fail "an organization name in a property-list project" \
  "App.xcodeproj/project.pbxproj:1: an organization's name" \
  "$(repository_with org-pbxproj App.xcodeproj/project.pbxproj \
    "$(printf '%s = "Alex Doe";' ORGANIZATIONNAME)")"

# The header Xcode's file templates write.
expect fail "a Created by header" \
  "Sources/Tuner.swift:2: a file header naming who created it" \
  "$(repository_with header Sources/Tuner.swift "$(printf '//\n//  %s by Alex Doe on 12/23/26.' Created)")"

# Only what git tracks: a scratch file stays out of it.
untracked="$(repository_with untracked Clean.md "Nothing here")"
printf '%s/alex\n' "${users}" >"${untracked}/scratch.txt"
expect pass "an untracked file" "no personal details in 2 tracked files" "${untracked}"

# What the commit holds, as staged: a home staged and then edited out of the
# working copy still fails, and one not yet staged waits for its commit.
staged="$(repository_with staged Notes.md "Built in ${users}/alex/Developer")"
printf 'Built in ~/Developer\n' >"${staged}/Notes.md"
expect fail "a home staged, then edited out of the working copy" \
  "Notes.md:1: a home folder's path (${users}/alex)" "${staged}"
unstaged="$(repository_with unstaged Notes.md "Built in ~/Developer")"
printf 'Built in %s/alex/Developer\n' "${users}" >"${unstaged}/Notes.md"
expect pass "a home in an edit not yet staged" \
  "no personal details in 2 tracked files" "${unstaged}"

# A gate refuses to pass having checked nothing.
notrepo="${workdir}/notrepo"
mkdir -p "${notrepo}"
expect fail "a directory that is not a repository" "not in a git repository" "${notrepo}"
empty="${workdir}/empty"
mkdir -p "${empty}"
git -C "${empty}" init -q
expect fail "a repository tracking nothing" "git tracks no files here" "${empty}"

expect_output 2 "an argument" "Usage:" "${check}" extra

finish_tests
