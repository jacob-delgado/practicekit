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

# repository_with_plist makes a repository tracking a clean file and a
# property list, in the format given, with one string, and prints where it
# is.
#   repository_with_plist <name> <path> <xml1|binary1> <key> <value>
repository_with_plist() {
  local dir
  dir="$(repository_with "$1" "$2" "")"
  plutil -create "$3" "${dir}/$2"
  plutil -insert "$4" -string "$5" "${dir}/$2"
  git -C "${dir}" add "$2"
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
printf '{\n  "targets": [ { "%s": "" } ],\n  "build-settings": { "%s": "", "%s": "%s" },\n}\n' \
  legacy-team-id DEVELOPMENT_TEAM CODE_SIGN_IDENTITY "Apple Development" \
  >"${allowed}/App.xcodeproj/project.xcproj"
plutil -create binary1 "${allowed}/Settings.plist"
plutil -insert library -string "${users}/me/Music" "${allowed}/Settings.plist"
plutil -insert teamID -string "" "${allowed}/Settings.plist"
printf '%s = "";\n%s = "";\n' DEVELOPMENT_TEAM ORGANIZATIONNAME >"${allowed}/App.pbxproj"
printf 'Set %s: to nothing, and keep out the header saying who created a file.\n%s by a script on each build, the list is new.\n' \
  organizationName Created >"${allowed}/Notes.md"
printf 'Signing: %s: Xcode writes the team here.\n%s = the attribute a target keeps.\n' \
  legacy-team-id DevelopmentTeam >>"${allowed}/Notes.md"
printf '%s = - // ad hoc: no certificate, so no team\n' CODE_SIGN_IDENTITY >"${allowed}/Base.xcconfig"
printf '{"library": "%s\\/me\\/Music"}\n' "${escaped_users}" >"${allowed}/Tests/Library.json"
git -C "${allowed}" add .
expect pass "made-up homes, also in a binary property list, an empty team and organization, a certificate's kind, ad-hoc signing, prose" \
  "check-privacy: no personal details in 7 tracked files" "${allowed}"

# A home folder of someone real, from a log or a setting.
expect fail "a home folder's path" \
  "Notes.md:1: a home folder's path (${users}/alex)" \
  "$(repository_with home Notes.md "Built in ${users}/alex/Developer/practicekit")"

# One in a file the app wrote, with JSON's escaped slashes.
expect fail "a home folder's path in JSON with escaped slashes" \
  "Library.json:1: a home folder's path (${users}/alex)" \
  "$(repository_with escaped Library.json "$(printf '{"library": "%s\\/alex\\/Music"}' "${escaped_users}")")"

# One in a binary property list, which git grep doesn't read.
expect fail "a home folder's path in a binary property list" \
  "Settings.plist: a home folder's path (${users}/alex)" \
  "$(repository_with_plist binary-home Settings.plist binary1 library "${users}/alex/Music")"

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
expect fail "a team in a property-list project's target attributes" \
  "App.xcodeproj/project.pbxproj:1: a development team" \
  "$(repository_with team-attributes App.xcodeproj/project.pbxproj \
    "$(printf '%s = AB12CD34EF;' DevelopmentTeam)")"
expect fail "a team in a property list, its key and value on two lines" \
  "ExportOptions.plist: a development team" \
  "$(repository_with_plist team-plist ExportOptions.plist xml1 teamID AB12CD34EF)"
expect fail "a development team in an xcconfig" \
  "Base.xcconfig:1: a development team" \
  "$(repository_with team-xcconfig Base.xcconfig "$(printf '%s=AB12CD34EF' DEVELOPMENT_TEAM)")"
expect fail "a development team for one SDK in an xcconfig" \
  "Base.xcconfig:1: a development team" \
  "$(repository_with team-sdk Base.xcconfig "$(printf '%s[sdk=macosx*] = AB12CD34EF' DEVELOPMENT_TEAM)")"

# A signing certificate's full name holds its owner's and their team's.
expect fail "a signing certificate's full name" \
  "App.xcodeproj/project.xcproj:1: a signing certificate's full name" \
  "$(repository_with certificate App.xcodeproj/project.xcproj \
    "$(printf '    "%s[sdk=macosx*]": "Apple Development: Alex Doe (AB12CD34EF)",' CODE_SIGN_IDENTITY)")"

# Each person's own Xcode state sits in a folder named for their account.
expect fail "a person's own Xcode state" \
  "App.xcodeproj/xcuserdata/alex.xcuserdatad/xcschemes/xcschememanagement.plist: a person's own Xcode state" \
  "$(repository_with_plist user-state App.xcodeproj/xcuserdata/alex.xcuserdatad/xcschemes/xcschememanagement.plist xml1 SchemeUserState "")"

# The organization a new project asks for, and the File inspector's
# Organization field.
expect fail "an organization name in a JSON project" \
  "App.xcodeproj/project.xcproj:1: an organization's name" \
  "$(repository_with org-xcproj App.xcodeproj/project.xcproj \
    "$(printf '  "%s": "Alex Doe",' organization)")"
expect fail "an organization name in a property list" \
  "App.xcodeproj/xcshareddata/IDETemplateMacros.plist: an organization's name" \
  "$(repository_with_plist org-plist App.xcodeproj/xcshareddata/IDETemplateMacros.plist xml1 ORGANIZATIONNAME "Alex Doe")"
expect fail "an organization name in a property-list project" \
  "App.xcodeproj/project.pbxproj:1: an organization's name" \
  "$(repository_with org-pbxproj App.xcodeproj/project.pbxproj \
    "$(printf '%s = "Alex Doe";' ORGANIZATIONNAME)")"

# The header Xcode's file templates write, in each comment their files
# take: Swift's, a shell script's or a file list's, a CLIPS file's, a
# property list's or a privacy manifest's XML comment, and a strings
# file's block comment.
expect fail "a Created by header" \
  "Sources/Tuner.swift:2: a file header naming who created it" \
  "$(repository_with header Sources/Tuner.swift "$(printf '//\n//  %s by Alex Doe on 12/23/26.' Created)")"
expect fail "a Created by header in a shell script" \
  "scripts/tidy.sh:3: a file header naming who created it" \
  "$(repository_with header-shell scripts/tidy.sh "$(printf '#!/bin/sh\n#\n#  %s by Alex Doe on 12/23/26.' Created)")"
expect fail "a Created by header in a file list" \
  "Inputs.xcfilelist:2: a file header naming who created it" \
  "$(repository_with header-list Inputs.xcfilelist "$(printf '#\n#  %s by Alex Doe on 12/23/26.' Created)")"
expect fail "a Created by header in a CLIPS file" \
  "Rules.clp:2: a file header naming who created it" \
  "$(repository_with header-clips Rules.clp "$(printf ';\n;  %s by Alex Doe on 12/23/26.' Created)")"
expect fail "a Created by header in a privacy manifest's XML comment" \
  "PrivacyInfo.xcprivacy:3: a file header naming who created it" \
  "$(repository_with header-xml PrivacyInfo.xcprivacy "$(printf '<!--\n   PrivacyInfo.xcprivacy\n   %s by Alex Doe on 12/23/26.\n-->' Created)")"
expect fail "a Created by header in a strings file's block comment" \
  "Localizable.strings:2: a file header naming who created it" \
  "$(repository_with header-strings Localizable.strings "$(printf '/*\n  %s by Alex Doe on 12/23/26.\n*/' Created)")"

# A property list it can't read fails, rather than going unchecked.
expect fail "a property list plutil can't read" \
  "Broken.plist: plutil can't read it as a property list" \
  "$(repository_with unreadable Broken.plist 'not a plist <<<')"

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
