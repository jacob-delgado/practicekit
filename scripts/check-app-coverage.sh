#!/usr/bin/env bash
#
# Fail if the app's own code is less covered by the UI tests than its floor.
#
# Usage:
#   scripts/check-app-coverage.sh <min-lines> <coverage.json>...
#
# Each coverage file is `xcrun xccov view --archive --json <result.xcresult>`
# from a UI test run with coverage gathered (project.yml turns it on): every
# line of every file, and whether it ran. A line counts as covered when any
# of the runs ran it, so the parts of a suite that CI runs side by side are
# measured as one. It reads lines, not xccov's report: the report counts a
# line once for each closure that holds it (526 lines in a file of 325), and
# both xccov's merge and xcresulttool's dropped lines that one part alone had
# covered (2026-12-06).
#
# Only files under App/Sources/ count, and none under App/Sources/Testing/:
# those are UI-test hooks, not the app. The package's code has its own gate
# (check-coverage.sh); third-party code is in neither.
set -euo pipefail

usage() {
  sed -n '5,6p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

if (($# < 2)); then
  usage
  exit 2
fi
readonly min_lines="$1"
shift

if ! [[ "${min_lines}" =~ ^[0-9]+$ ]] || ((min_lines > 100)); then
  echo "check-app-coverage: the floor must be a whole percentage, got '${min_lines}'" >&2
  exit 2
fi
for coverage in "$@"; do
  if [[ ! -f "${coverage}" ]]; then
    echo "check-app-coverage: no coverage file at ${coverage}" >&2
    exit 2
  fi
done

# "<covered> <executable>" over the app's lines, a line covered if any run ran it.
if ! totals="$(jq -n -r '
  reduce (inputs | to_entries[]
    | select(.key | test("/App/Sources/"))
    | select(.key | test("/App/Sources/Testing/") | not)
    | .key as $path
    | .value[] | select(.isExecutable)
    | {key: "\($path):\(.line)", ran: ((.executionCount // 0) > 0)}) as $line
    ({}; .[$line.key] |= (. == true or $line.ran))
  | if length == 0 then error("no App/Sources lines in the coverage") else . end
  | [(map(select(.)) | length), length] | @tsv' \
  "$@" 2>&1)"; then
  echo "check-app-coverage: cannot read the coverage: ${totals}" >&2
  exit 2
fi
read -r covered total <<<"${totals}"

percent="$(awk -v c="${covered}" -v t="${total}" 'BEGIN { printf "%.1f", 100 * c / t }')"
echo "check-app-coverage: lines ${percent}% (floor ${min_lines})"
if awk -v p="${percent}" -v f="${min_lines}" 'BEGIN { exit !(p < f) }'; then
  echo "check-app-coverage: app line coverage ${percent}% is under the ${min_lines}% floor" >&2
  exit 1
fi
