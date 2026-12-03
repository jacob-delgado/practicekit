#!/usr/bin/env bash
#
# Fail if the app's own code is less covered by the UI tests than its floor.
#
# Usage:
#   scripts/check-app-coverage.sh <xccov-report.json> <min-lines>
#
# The report is `xcrun xccov view --report --json <result.xcresult>` from a
# UI test run with coverage gathered (project.yml turns it on). Only the
# PracticeKit.app target's files under App/Sources/ count, and none under
# App/Sources/Testing/: those are UI-test hooks, not the app. The package's
# code has its own gate (check-coverage.sh); third-party code is in neither.
set -euo pipefail

if [[ $# -ne 2 || ! -f "$1" ]]; then
  sed -n '3,6p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
fi
readonly report="$1" min_lines="$2"

if ! [[ "${min_lines}" =~ ^[0-9]+$ ]] || ((min_lines > 100)); then
  echo "check-app-coverage: the floor must be a whole percentage, got '${min_lines}'" >&2
  exit 2
fi

if ! totals="$(jq -r '
  [.targets[] | select(.name == "PracticeKit.app") | .files[]
    | select(.path | test("/App/Sources/"))
    | select(.path | test("/App/Sources/Testing/") | not)] as $files
  | if ($files | length) == 0 then error("no App/Sources files in the report") else . end
  | [($files | map(.coveredLines) | add), ($files | map(.executableLines) | add)] | @tsv' \
  "${report}" 2>&1)"; then
  echo "check-app-coverage: cannot read ${report}: ${totals}" >&2
  exit 2
fi
read -r covered total <<<"${totals}"

percent="$(awk -v c="${covered}" -v t="${total}" 'BEGIN { printf "%.1f", (t == 0 ? 100 : 100 * c / t) }')"
echo "check-app-coverage: lines ${percent}% (floor ${min_lines})"
if awk -v p="${percent}" -v f="${min_lines}" 'BEGIN { exit !(p < f) }'; then
  echo "check-app-coverage: app line coverage ${percent}% is under the ${min_lines}% floor" >&2
  exit 1
fi
