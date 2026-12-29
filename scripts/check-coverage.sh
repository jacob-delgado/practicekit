#!/usr/bin/env bash
#
# Fail if line or region coverage of the package's Sources is under its floor.
#
# Usage:
#   scripts/check-coverage.sh <coverage.json> <min-lines> <min-regions>
#
# The JSON is llvm-cov's export over the unit tests' profile
# (scripts/package-coverage.sh). Only files under a Sources/ directory
# count, and none under .build/ or SourcePackages/, where SwiftPM and
# xcodebuild check out a dependency, which has a Sources/ too: tests and
# third-party code are not the code being measured. Regions are
# llvm-cov's closest thing to branch coverage for Swift: each arm of an `if`,
# `guard` or `switch` is a region, so a never-taken error path shows up.
#
# The floors live in justfile (coverage_min_lines, coverage_min_regions),
# never in prose. They guard against regressions; raising one is a deliberate
# choice once real coverage has grown, never an automatic ratchet. The script
# prints floor(measured) - 2 as the most a floor could be raised to.
set -euo pipefail

if [[ $# -ne 3 || ! -f "$1" ]]; then
  sed -n '3,6p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
fi
readonly report="$1" min_lines="$2" min_regions="$3"

for floor in "${min_lines}" "${min_regions}"; do
  if ! [[ "${floor}" =~ ^[0-9]+$ ]] || ((floor > 100)); then
    echo "check-coverage: a floor must be a whole percentage, got '${floor}'" >&2
    exit 2
  fi
done

# covered and total for lines and regions, summed over Sources files.
if ! totals="$(jq -r '
  [.data[0].files[] | select(.filename | test("/Sources/"))
    | select(.filename | test("/([.]build|SourcePackages)/") | not)] as $files
  | if ($files | length) == 0 then error("no Sources files in the report") else . end
  | [($files | map(.summary.lines.covered) | add), ($files | map(.summary.lines.count) | add),
     ($files | map(.summary.regions.covered) | add), ($files | map(.summary.regions.count) | add)]
  | @tsv' "${report}" 2>&1)"; then
  echo "check-coverage: cannot read ${report}: ${totals}" >&2
  exit 2
fi
read -r lines_covered lines_total regions_covered regions_total <<<"${totals}"

# percent prints covered/total as a percentage with one decimal; 100 for none.
percent() {
  awk -v covered="$1" -v total="$2" 'BEGIN { printf "%.1f", (total == 0 ? 100 : 100 * covered / total) }'
}

# below prints "yes" when a percentage is under a floor, and "no" otherwise.
below() {
  awk -v value="$1" -v floor="$2" 'BEGIN { print (value < floor ? "yes" : "no") }'
}

lines_pct="$(percent "${lines_covered}" "${lines_total}")"
regions_pct="$(percent "${regions_covered}" "${regions_total}")"
echo "check-coverage: lines ${lines_pct}% (floor ${min_lines}), regions ${regions_pct}% (floor ${min_regions})"
echo "  ratchet targets: lines $(awk -v p="${lines_pct}" 'BEGIN { print int(p) - 2 }'), regions $(awk -v p="${regions_pct}" 'BEGIN { print int(p) - 2 }')"

lines_low="$(below "${lines_pct}" "${min_lines}")"
regions_low="$(below "${regions_pct}" "${min_regions}")"

failed=0
if [[ "${lines_low}" == yes ]]; then
  echo "check-coverage: line coverage ${lines_pct}% is under the ${min_lines}% floor" >&2
  failed=1
fi
if [[ "${regions_low}" == yes ]]; then
  echo "check-coverage: region coverage ${regions_pct}% is under the ${min_regions}% floor" >&2
  failed=1
fi
exit "${failed}"
