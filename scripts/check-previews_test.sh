#!/usr/bin/env bash
#
# Tests for check-previews.sh: a file under App/Sources that declares a View
# must have a #Preview; one that presents an alert or a dialog, View or not,
# must draw its words with AlertWords in a preview; what is neither, or only
# names one in a comment or a string, must not trip it; and the gate must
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

# What presents an alert or a dialog draws its words in a preview, View or
# not: the words it presents are written there, and show in no other
# preview, and an alert presented in a preview crashes its host.
presents_cases=(
  'struct Asks: ViewModifier {
    func body(content: Content) -> some View {
        content
            .alert("Stop?", isPresented: .constant(true)) {}
    }
}'
  'struct Asks: ViewModifier {
    func body(content: Content) -> some View {
        content.alert("Stop?", isPresented: .constant(true)) {}
    }
}'
  'struct Confirms: ViewModifier {
    func body(content: Content) -> some View {
        content
            .confirmationDialog("Move?", isPresented: .constant(true)) {}
    }
}'
  'extension View {
    func asksToStop() -> some View { self.alert("Stop?", isPresented: .constant(true)) {} }
}'
  'enum Opens {
    static func open() { NSAlert().runModal() }
}'
  'struct Halves: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(width / 2).alert("Stop?", isPresented: .constant(true)) {}
    }
}'
  'struct Asks: View {
    var body: some View { Text("Hi").alert("Stop?", isPresented: .constant(true)) {} }
}

#Preview("Typical") {
    Asks()
}'
  'struct Asks: ViewModifier {
    func body(content: Content) -> some View {
        content.alert("Stop?", isPresented: .constant(true)) {}
    }
}

#Preview("Asked") {
    Text("Stop?")
}'
)
for index in "${!presents_cases[@]}"; do
  expect_output fail "no preview of what presents: case ${index}" \
    "App/Sources/Feature/Asks.swift: presents an alert or a dialog but no #Preview draws its words with AlertWords" \
    gate "$(repository_with "presents-${index}" App/Sources/Feature/Asks.swift \
      "${presents_cases[${index}]}")"
done
expect pass "what presents an alert, its words previewed" \
  "$(repository_with presents-previewed App/Sources/Asks.swift 'struct Asks: ViewModifier {
    func body(content: Content) -> some View {
        content.alert("Stop?", isPresented: .constant(true)) {}
    }
}

#Preview("Asked") {
    AlertWords(title: "Stop?", message: "What you practiced is kept.")
}')"

# A view that presents an alert counts twice in the success line: as a
# View with a preview, and as what presents, its words drawn.
expect_output pass "a view that presents, counted as both" \
  "all 2 file(s) declaring a View have a #Preview, and all 1 presenting an alert or a dialog draw their words with AlertWords" \
  gate "$(repository_with view-presents App/Sources/Asks.swift 'struct Asks: View {
    var body: some View { Text("Hi").alert("Stop?", isPresented: .constant(true)) {} }
}

#Preview("Asked") {
    AlertWords(title: "Stop?", message: "What you practiced is kept.")
}')"

# A sheet, a popover or an inspector presents a View of its own file, which
# has its own previews; an alert only named in a comment or a string, or
# a function of the app's named alert, presents nothing here.
not_presenting_cases=(
  'struct Presents: ViewModifier {
    func body(content: Content) -> some View {
        content.sheet(isPresented: .constant(true)) { Shown() }
    }
}'
  'struct Presents: ViewModifier {
    func body(content: Content) -> some View {
        content.popover(isPresented: .constant(true)) { Shown() }
    }
}'
  'struct Follows: ViewModifier {
    // Not an .alert(: the sheet in front says it.
    func body(content: Content) -> some View { content }
}'
  '/*
content.alert("Stop?", isPresented: .constant(true)) {}
*/'
  'enum Opens {
    static func open() { alert("Couldn'"'"'t open.") }
}'
  'enum Says {
    static let words = "Use .alert( or NSAlert( to ask."
}'
  'enum Says {
    static let words = """
        content.alert("Stop?", isPresented: .constant(true)) {}
        """
}'
  'struct Follows: ViewModifier {
    func body(content: Content) -> some View { content }  // then .alert( it
}'
)
for index in "${!not_presenting_cases[@]}"; do
  expect pass "presents nothing of its own: case ${index}" \
    "$(repository_with "not-presenting-${index}" App/Sources/Presents.swift \
      "${not_presenting_cases[${index}]}")"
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
