#!/usr/bin/env bash
#
# Fail when an app Swift file declares a View and has no #Preview, or
# presents an alert or a dialog and no preview draws its words with
# AlertWords.
#
# Usage:
#   scripts/check-previews.sh           # every tracked Swift file under App/Sources
#   scripts/check-previews.sh FILE...   # only these (the pre-commit hook's staged files)
#
# PREVIEWS_ROOT points it at another repository (the test's fixtures); by
# default it checks the one it lives in, from any directory.
#
# App/CLAUDE.md asks for a preview of every view, so a change to one can be
# checked by rendering it (Xcode's RenderPreview) rather than by running the
# app. This is the mechanical half of that rule: it cannot tell whether the
# previews cover the states a person reaches, only that a view has one.
#
# The decisions, each load-bearing:
#
#   PER FILE. A file that declares a View needs at least one #Preview. A
#   private row or panel shows in the preview of the view it belongs to, so
#   not every type needs its own.
#
#   A VIEW IS A TYPE THAT CONFORMS TO View: a struct, class, enum or extension
#   whose inheritance list names View (or SwiftUI.View), generic or not, or a
#   protocol that is a View itself: Shape, InsettableShape, NSViewRepresentable
#   and NSViewControllerRepresentable. A ViewModifier, a Layout, a ShapeStyle,
#   or View in a generic constraint (`<Content: View>`) is not one: they draw
#   nothing of their own.
#
#   WHAT PRESENTS AN ALERT OR A DIALOG DRAWS ITS WORDS IN A PREVIEW, View or
#   not: a file whose code calls SwiftUI's .alert( or .confirmationDialog(,
#   or makes an NSAlert(. Its title, message and buttons are written there
#   and show in no other preview, and an alert presented in a preview
#   crashes the preview's host (Xcode 27.3), so the preview draws them with
#   AlertWords, from the same named strings the alert reads. The gate holds
#   that the file has a #Preview and calls AlertWords( in its code; that
#   the call is in a preview, the build holds, as AlertWords is debug-only.
#
#   EXEMPT, AND WHY. A modifier that presents a sheet, a popover or an
#   inspector: what it presents is a View of its own file, previewed there
#   (PresentsExport's ExportSheet). One that presents nothing, following a
#   value (FindsCoverArt, SharesTheClick) or arranging a UI test's fixture
#   (ReviewsThisWeek): it draws nothing a preview could show. A call that
#   is only a function of the app's named alert, as `alert(` without a dot
#   is: the function's own file makes the NSAlert, and answers for it.
#
#   CODE ONLY. Comments (// and /* */) and string literals ("…", and """
#   blocks) are blanked before any pattern is read, so an alert or a
#   declaration named in either does not count, while a division or a path
#   before an .alert( on its line does not hide it. A string interpolating
#   a string of its own ("\(a ? "b" : "c")") is read as two strings, which
#   blanks the same text.
#
#   A PREVIEW is a line that starts with #Preview, so a comment that mentions
#   one does not count, nor a preview inside a /* */ comment.
#
#   NAMED FILES ARE READ AS THEY STAND, like the hook's other checks of staged
#   files (TestShape): an unstaged edit to a staged file is read with it.
#
#   TRACKED FILES ONLY. `git ls-files` lists what is committed or staged, so a
#   scratch file cannot fail the gate. Run over the whole app, the gate refuses
#   to pass having found no file, or no View: a broken pattern must not pass.
#
#   NO EXEMPTION LIST. App/Sources/Testing (the UI tests' fixtures) declares no
#   View today, and an empty mechanism is speculative generality. Add one when a
#   file genuinely earns it, with the reason written next to it.
set -euo pipefail

readonly repo_root="${PREVIEWS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
readonly sources="App/Sources"
# A type whose inheritance list names View: `struct Name: View {`, `private
# struct Name<Accessory: View>: Equatable, View {`, `extension Name: View`.
# The words before the keyword (attributes, access) may not start with a
# slash, so a declaration in a comment does not count.
readonly view_pattern='^[[:space:]]*([^[:space:]/][^[:space:]]*[[:space:]]+)*(struct|class|enum|extension)[[:space:]]+[A-Za-z_][A-Za-z0-9_.]*(<[^>]*>)?[[:space:]]*:[[:space:]]*([A-Za-z_][A-Za-z0-9_.]*[[:space:]]*,[[:space:]]*)*(SwiftUI\.)?(View|Shape|InsettableShape|NSViewRepresentable|NSViewControllerRepresentable)([[:space:]]*[,{]|[[:space:]]+where|[[:space:]]*$)'
readonly preview_pattern='^[[:space:]]*#Preview([[:space:](]|$)'
# What presents an alert or a dialog, in code with its comments and strings
# blanked: SwiftUI's `.alert(` or `.confirmationDialog(`, chained or on a
# value (`content.alert(`), or AppKit's `NSAlert(`. Not `alert(` alone: a
# function of the app's named alert, whose own file makes the NSAlert.
readonly presents_pattern='[.](alert|confirmationDialog)[[:space:]]*[(]|(^|[^A-Za-z0-9_])NSAlert[[:space:]]*[(]'
# A preview of an alert's words: a call of AlertWords.
readonly words_pattern='(^|[^A-Za-z0-9_])AlertWords[[:space:]]*[(]'

usage() {
  sed -n '3,12p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

# code_of prints a Swift file with its comments and string literals blanked,
# line for line: what is in a /* */ or after a //, and what is between the
# quotes of a "…" or a """ block, which keeps its quotes. A /* or // inside a
# string is part of the string; a " inside a comment, of the comment.
#   code_of <file>
code_of() {
  awk '
    {
      line = $0
      out = ""
      i = 1
      n = length(line)
      while (i <= n) {
        if (in_block) {
          close_at = index(substr(line, i), "*/")
          if (close_at == 0) { i = n + 1; break }
          i += close_at + 1
          in_block = 0
          continue
        }
        if (in_multiline) {
          close_at = index(substr(line, i), "\"\"\"")
          if (close_at == 0) { i = n + 1; break }
          out = out "\"\"\""
          i += close_at + 2
          in_multiline = 0
          continue
        }
        two = substr(line, i, 2)
        if (two == "//") { break }
        if (two == "/*") { in_block = 1; i += 2; continue }
        if (substr(line, i, 3) == "\"\"\"") {
          out = out "\"\"\""
          in_multiline = 1
          i += 3
          continue
        }
        c = substr(line, i, 1)
        if (c == "\"") {
          out = out "\"\""
          i++
          while (i <= n) {
            c = substr(line, i, 1)
            if (c == "\\") { i += 2; continue }
            i++
            if (c == "\"") break
          }
          continue
        }
        out = out c
        i++
      }
      print out
    }
  ' "$1"
}

case "${1:-}" in
  -*)
    usage
    exit 2
    ;;
  *) ;;
esac

if ! cd "${repo_root}" 2>/dev/null; then
  echo "check-previews: cannot open ${repo_root}." >&2
  exit 2
fi

whole_app=false
if (($# > 0)); then
  files=("$@")
else
  whole_app=true
  # Captured up front: a `git ls-files` failing inside a process substitution
  # would escape set -e and leave the gate passing on nothing checked.
  if ! tracked="$(git ls-files "${sources}/*.swift")"; then
    echo "check-previews: could not list tracked files with git." >&2
    exit 2
  fi
  if [[ -z "${tracked}" ]]; then
    echo "check-previews: git listed no Swift files under ${sources} — refusing to pass having checked nothing." >&2
    exit 2
  fi
  files=()
  while IFS= read -r file; do
    files+=("${file}")
  done <<<"${tracked}"
fi

checked=0
views=0
presenters=0
missing=0
for file in "${files[@]}"; do
  # A tracked file deleted in the working tree has nothing to check.
  [[ -f "${file}" ]] || continue
  checked=$((checked + 1))
  code="$(code_of "${file}")"
  has_preview=false
  if grep -Eq "${preview_pattern}" <<<"${code}"; then has_preview=true; fi
  problems=()
  if grep -Eq "${view_pattern}" <<<"${code}"; then
    views=$((views + 1))
    if [[ "${has_preview}" == false ]]; then problems+=("declares a View but has no #Preview"); fi
  fi
  if grep -Eq "${presents_pattern}" <<<"${code}"; then
    presenters=$((presenters + 1))
    if [[ "${has_preview}" == false ]] || ! grep -Eq "${words_pattern}" <<<"${code}"; then
      problems+=("presents an alert or a dialog but no #Preview draws its words with AlertWords")
    fi
  fi
  if ((${#problems[@]} > 0)); then
    for problem in "${problems[@]}"; do echo "${file}: ${problem}" >&2; done
    missing=$((missing + 1))
  fi
done

if ((checked == 0)); then
  echo "check-previews: none of the files named exists — refusing to pass having checked nothing." >&2
  exit 2
fi

if [[ "${whole_app}" == true ]] && ((views == 0)); then
  echo "check-previews: found no View under ${sources} — refusing to pass on a pattern that matches nothing." >&2
  exit 2
fi

if ((missing > 0)); then
  echo >&2
  echo "check-previews: ${missing} file(s) declare a View with no #Preview, or present an alert or a dialog whose words no preview draws." >&2
  echo "Add one named for each state a person reaches, from sample data; an alert's words drawn with AlertWords (App/CLAUDE.md, Previews)." >&2
  exit 1
fi

echo "check-previews: all ${views} file(s) declaring a View have a #Preview, and all ${presenters} presenting an alert or a dialog draw their words with AlertWords."
