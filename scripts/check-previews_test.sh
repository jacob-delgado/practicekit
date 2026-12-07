#!/usr/bin/env bash
#
# Tests for check-previews.sh: a file under App/Sources that declares a View
# must have a #Preview, what is not a View must not trip it, and the gate must
# never report success having checked nothing.
#
# Usage:
#   scripts/check-previews_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly check="${here}/check-previews.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

readonly previewed='struct Shown: View {
    var body: some View { Text("Hi") }
}

#Preview("Typical") {
    Shown()
}'

# repository makes a repository tracking a previewed view, and prints where it
# is.
#   repository <name>
repository() {
  local dir="${workdir}/$1"
  mkdir -p "${dir}/App/Sources"
  git -C "${dir}" init -q
  printf '%s\n' "${previewed}" >"${dir}/App/Sources/Shown.swift"
  git -C "${dir}" add App/Sources/Shown.swift
  printf '%s\n' "${dir}"
}

# repository_with makes a repository tracking a previewed view and a file at
# path holding text, and prints where it is.
#   repository_with <name> <path> <text>
repository_with() {
  local dir
  dir="$(repository "$1")"
  mkdir -p "$(dirname "${dir}/$2")"
  printf '%s\n' "$3" >"${dir}/$2"
  git -C "${dir}" add "$2"
  printf '%s\n' "${dir}"
}

# gate runs the gate over the repository at dir, with any files named.
#   gate <dir> [file...]
gate() {
  local dir="$1"
  shift
  PREVIEWS_ROOT="${dir}" "${check}" "$@"
}

# expect runs the gate over a repository and compares its exit to pass or fail.
#   expect <pass|fail> <name> <dir>
expect() {
  expect_exit "$1" "$2" gate "$3"
}

# A directory that is not a git repository: git cannot list its files, and the
# gate must refuse rather than pass on nothing checked.
notrepo="${workdir}/notrepo"
mkdir -p "${notrepo}/App/Sources"
printf 'struct Bare: View {}\n' >"${notrepo}/App/Sources/Bare.swift"
expect_output fail "a directory that is not a repository" "could not list tracked files" \
  gate "${notrepo}"

# Run from elsewhere, the gate still reads the repository it is pointed at.
expect_exit pass "run from another directory" \
  run_in "${workdir}" env PREVIEWS_ROOT="$(repository elsewhere)" "${check}"

# A repository with no Swift under App/Sources must not pass either.
empty="${workdir}/empty"
mkdir -p "${empty}"
git -C "${empty}" init -q
printf '# notes\n' >"${empty}/README.md"
git -C "${empty}" add README.md
expect_output fail "a repository with no app Swift files" "refusing to pass having checked nothing" \
  gate "${empty}"

# Nor one whose app declares no View: the pattern may be what broke.
noviews="${workdir}/noviews"
mkdir -p "${noviews}/App/Sources"
git -C "${noviews}" init -q
printf 'struct Model {}\n' >"${noviews}/App/Sources/Model.swift"
git -C "${noviews}" add App/Sources/Model.swift
expect_output fail "an app that declares no View" "found no View" gate "${noviews}"

expect pass "a view with a preview" "$(repository typical)"
expect pass "a preview with no name" \
  "$(repository_with unnamed App/Sources/Plain.swift 'struct Plain: View {}
#Preview {
    Plain()
}')"
expect pass "a preview inside #if DEBUG" \
  "$(repository_with debug App/Sources/Plain.swift 'struct Plain: View {}
#if DEBUG
    #Preview("Typical") {
        Plain()
    }
#endif')"

# Every way to declare a View, without a preview, fails and names the file.
missing_cases=(
  'struct Bare: View {'
  'private struct Row: View {'
  '@MainActor final class Holder: View {'
  'struct Row: Equatable, View {'
  'struct Row: View, Equatable {'
  'struct Header<Accessory: View>: View {'
  'struct Card<Chart: View, Values: View>: View where Chart: Equatable {'
  'struct Plain: SwiftUI.View {'
  'extension Song: View {'
  'struct Tight:View{'
  'struct Wave: Shape {'
  'struct Ring: InsettableShape {'
  'struct Meter: NSViewRepresentable {'
  'struct Host: NSViewControllerRepresentable {'
)
for index in "${!missing_cases[@]}"; do
  declaration="${missing_cases[${index}]}"
  expect_output fail "no preview for: ${declaration}" \
    "App/Sources/Feature/Missing.swift: declares a View but has no #Preview" \
    gate "$(repository_with "missing-${index}" App/Sources/Feature/Missing.swift "${declaration}")"
done

# What is not a View needs no preview.
not_view_cases=(
  'struct Follows: ViewModifier {'
  'struct Wrapper<Content: View>: ViewModifier {'
  'struct Rows: Layout {'
  'struct Model {'
  '// struct Old: View {'
  '/// A row, like struct Row: View {.'
  'let viewCount = 1'
  'struct Wave: ShapeStyle {'
  '/*
struct Old: View {
*/'
)
for index in "${!not_view_cases[@]}"; do
  declaration="${not_view_cases[${index}]}"
  expect pass "not a View: ${declaration}" \
    "$(repository_with "not-view-${index}" App/Sources/Other.swift "${declaration}")"
done

# A comment that mentions a preview is not one, nor a preview commented out.
expect_output fail "a preview only in a comment" \
  "App/Sources/Row.swift: declares a View but has no #Preview" \
  gate "$(repository_with commented App/Sources/Row.swift 'struct Row: View {}
// #Preview("Typical") is to come')"
expect_output fail "a preview in a block comment" \
  "App/Sources/Row.swift: declares a View but has no #Preview" \
  gate "$(repository_with block App/Sources/Row.swift 'struct Row: View {}
/*
#Preview("Typical") {
    Row()
}
*/')"

# Only tracked files under App/Sources are checked.
expect pass "a view outside App/Sources" \
  "$(repository_with package Packages/P/Sources/Chart.swift 'struct Chart: View {}')"
untracked="$(repository untracked)"
printf 'struct Scratch: View {}\n' >"${untracked}/App/Sources/Scratch.swift"
expect pass "an untracked view without a preview" "${untracked}"

# Named files (the pre-commit hook's staged files) are checked alone.
named="$(repository_with named App/Sources/Row.swift 'struct Row: View {}')"
expect_output fail "a named view without a preview" \
  "App/Sources/Row.swift: declares a View but has no #Preview" \
  gate "${named}" App/Sources/Row.swift
expect_exit pass "a named view with a preview" gate "${named}" App/Sources/Shown.swift
printf 'struct Model {}\n' >"${named}/App/Sources/Model.swift"
expect_exit pass "a named file with no View" gate "${named}" App/Sources/Model.swift
expect_output fail "a named file that does not exist" "refusing to pass having checked nothing" \
  gate "${named}" App/Sources/Gone.swift
expect_exit 2 "an option it does not know" gate "${named}" --list

finish_tests
