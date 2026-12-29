#!/usr/bin/env bash
#
# Fail when an app Swift file declares a View, or presents an alert or a
# dialog, and has no #Preview.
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
#   nothing of their own. A declaration in a comment is not one either.
#
#   WHAT PRESENTS AN ALERT OR A DIALOG NEEDS ONE TOO, View or not: a file whose
#   code calls SwiftUI's .alert( or .confirmationDialog(, outside a comment.
#   Its title,
#   message and buttons are written there and show in no other preview, so a
#   ViewModifier that asks a question is previewed like a view. A modifier that
#   presents a sheet, a popover or an inspector needs none: what it presents
#   is a View of its own file, previewed there (PresentsExport's ExportSheet).
#   Nor does one that presents nothing: it follows a value (FindsCoverArt,
#   SharesTheClick, the window's followers), or arranges a UI test's fixture
#   (ReviewsThisWeek), and draws nothing a preview could show.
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
# SwiftUI's modifier presenting an alert or a dialog, before any // on its
# line: `.alert(` chained, or `content.alert(`. Not a function of the app's
# named alert, such as one running an NSAlert, which no preview can show.
readonly presents_pattern='^[^/]*\.(alert|confirmationDialog)[[:space:]]*\('

usage() {
  sed -n '3,11p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

# code_of prints a Swift file with its /* */ comments blanked, line for line.
# A /* after // is part of that line comment, not the start of a block.
#   code_of <file>
code_of() {
  awk '
    {
      rest = $0
      out = ""
      while (rest != "") {
        if (in_block) {
          close_at = index(rest, "*/")
          if (close_at == 0) { rest = ""; break }
          rest = substr(rest, close_at + 2)
          in_block = 0
          continue
        }
        open_at = index(rest, "/*")
        line_at = index(rest, "//")
        if (open_at == 0 || (line_at > 0 && line_at < open_at)) {
          out = out rest
          rest = ""
        } else {
          out = out substr(rest, 1, open_at - 1)
          rest = substr(rest, open_at + 2)
          in_block = 1
        }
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
  if grep -Eq "${view_pattern}" <<<"${code}"; then
    views=$((views + 1))
    needs="declares a View"
  elif grep -Eq "${presents_pattern}" <<<"${code}"; then
    presenters=$((presenters + 1))
    needs="presents an alert or a dialog"
  else
    continue
  fi
  if ! grep -Eq "${preview_pattern}" <<<"${code}"; then
    echo "${file}: ${needs} but has no #Preview" >&2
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
  echo "check-previews: ${missing} file(s) declare a View, or present an alert or a dialog, with no #Preview." >&2
  echo "Add one named for each state a person reaches, from sample data (App/CLAUDE.md, Previews)." >&2
  exit 1
fi

echo "check-previews: all ${views} file(s) declaring a View, and ${presenters} presenting an alert or a dialog, have a #Preview."
