#!/usr/bin/env bash
#
# Warn past the soft target, fail past the hard ceiling.
#
# Usage:
#   scripts/check-file-length.sh          # the gate
#   scripts/check-file-length.sh --list   # every file and its length, longest first
#
# CLAUDE.md asks for source files under ~500 lines, on the reasoning that a
# longer file is usually carrying more than one concern. This is the
# mechanical half of that guidance (ported from jacob-delgado/workflow).
#
# Two thresholds, so the guidance nudges without blocking a file that has a
# genuine reason to be long: 500 is the SOFT target (past it the gate warns but
# still passes), and the HARD ceiling is where a file is refused: 800 for
# source, 700 for a test file.
#
# The decisions, each load-bearing:
#
#   TRACKED FILES ONLY. `git ls-files` measures what is committed or staged, so
#   scratch files and build output cannot fail the gate, and a new file starts
#   counting the moment it is `git add`ed.
#
#   SWIFT, SHELL AND THE C/C++ SHIMS. These are the languages whose length says
#   something about design here. Markdown is prose and grows legitimately; YAML
#   and JSON are configuration whose length is dictated by what it configures.
#
#   VENDORED CODE IS EXEMPT. Third-party sources (spikes/*/Vendor/, any ThirdParty/)
#   are copied verbatim at a pinned version; their length is not ours to design.
#
#   TESTS COUNT, AND SOONER. A test file grows a case at a time, each one too
#   small to prompt a split, so it is refused at 700: by then it holds the
#   cases of more than one behavior, and splits along them. A test file is any
#   file under a Tests/ or UITests/ directory, or a script test (_test.sh).
#
#   NO EXEMPTION LIST. There is nothing to exempt today, and an empty mechanism
#   is speculative generality. Add one when a file genuinely earns it, with the
#   reason written next to the number.
set -euo pipefail

readonly default_max=800
readonly default_test_max=700
readonly default_soft=500

usage() {
  sed -n '3,7p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

mode="gate"
max="${FILE_LENGTH_MAX:-${default_max}}"
test_max="${FILE_LENGTH_TEST_MAX:-${default_test_max}}"
soft="${FILE_LENGTH_SOFT:-${default_soft}}"

case "${1:-}" in
  "") ;;
  --list) mode="list" ;;
  *)
    usage
    exit 2
    ;;
esac

for name in max test_max soft; do
  # A non-numeric threshold would make the arithmetic below compare strings and
  # silently pass everything, which is the one failure mode a gate must not have.
  if ! [[ "${!name}" =~ ^[1-9][0-9]*$ ]]; then
    echo "check-file-length: ${name} must be a positive integer, got '${!name}'" >&2
    exit 2
  fi
done

if ((soft > max)); then
  # A soft target above the hard ceiling would warn on files that already fail.
  soft="${max}"
fi

# Captured up front: a `git ls-files` failing inside a process substitution
# would escape set -e and leave the gate passing on nothing measured.
if ! tracked="$(git ls-files '*.swift' '*.sh' '*.c' '*.cpp' '*.h' '*.hpp')"; then
  echo "check-file-length: could not list tracked files with git." >&2
  exit 2
fi

if [[ -z "${tracked}" ]]; then
  echo "check-file-length: git listed no Swift, shell or C/C++ files — refusing to pass having measured nothing." >&2
  exit 2
fi

# Vendored code is exempt (see the header). Filtered after the empty check
# above, so a broken git still stops the gate.
tracked="$(printf '%s\n' "${tracked}" | grep -v -E -e '^spikes/[^/]*/Vendor/' -e '(^|/)ThirdParty/' || true)"

# ceiling is the hard ceiling a file is held to.
ceiling() {
  case "$1" in
    */Tests/* | Tests/* | */UITests/* | UITests/* | *_test.sh) echo "${test_max}" ;;
    *) echo "${max}" ;;
  esac
}

# Tab-delimited: a path containing a space must not re-split into a bogus count.
lengths() {
  local file lines
  while IFS= read -r file; do
    [[ -f "${file}" ]] || continue
    lines="$(wc -l <"${file}" | tr -d '[:space:]')"
    printf '%s\t%s\t%s\n' "${lines}" "$(ceiling "${file}")" "${file}"
  done <<<"${tracked}" | sort -rn
}

if [[ "${mode}" == "list" ]]; then
  lengths | awk -F'\t' -v soft="${soft}" \
    '{ tag = ($1 > $2 ? "  <= OVER" : ($1 > soft ? "  <= soft" : "")); printf "%5d  %s%s\n", $1, $3, tag }'
  exit 0
fi

over=0
warned=0
while IFS=$'\t' read -r lines hard file; do
  if ((lines > hard)); then
    echo "${file}: ${lines} lines (hard ceiling ${hard})" >&2
    over=$((over + 1))
  elif ((lines > soft)); then
    echo "${file}: ${lines} lines (over the ${soft}-line soft target)" >&2
    warned=$((warned + 1))
  fi
done < <(lengths)

if ((over > 0)); then
  echo >&2
  echo "check-file-length: ${over} file(s) over the hard ceiling: ${max} lines for source, ${test_max} for tests." >&2
  echo "Split by concern — a file this long is usually holding more than one." >&2
  exit 1
fi

if ((warned > 0)); then
  echo "check-file-length: ${warned} file(s) over the ${soft}-line soft target (warning only), all within their ceilings."
  exit 0
fi

echo "check-file-length: every tracked Swift, shell and C/C++ file is within the ${soft}-line soft target."
