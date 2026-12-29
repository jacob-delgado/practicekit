#!/usr/bin/env bash
#
# Print the packages' coverage report as llvm-cov JSON, from every test bundle.
#
# Usage:
#   scripts/package-coverage.sh <products-dir> <profile>
#
# <products-dir> holds the test bundles of a run with coverage, and
# <profile> the coverage profile it wrote: under xcodebuild's DerivedData,
# Build/Products/Debug and Build/ProfileData/<id>/Coverage.profdata.
# Every bundle's binary goes to llvm-cov, so every module the tests run is
# counted, with its regions, which xccov's report lacks and the region
# floor reads (check-coverage.sh).
set -euo pipefail

if [[ $# -ne 2 ]]; then
  sed -n '3,6p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
fi
readonly products="$1" profile="$2"

if [[ ! -f "${profile}" ]]; then
  echo "package-coverage: no coverage profile ${profile}; run the unit tests with coverage first (just test-cover)" >&2
  exit 2
fi

objects=()
for bundle in "${products}"/*Tests.xctest; do
  [[ -d "${bundle}" ]] || continue
  name="$(basename "${bundle}" .xctest)"
  objects+=("-object" "${bundle}/Contents/MacOS/${name}")
done
if ((${#objects[@]} == 0)); then
  echo "package-coverage: no test bundles in ${products}" >&2
  exit 2
fi

# llvm-cov takes the first binary bare and the rest after -object.
xcrun llvm-cov export -summary-only -instr-profile "${profile}" "${objects[@]:1}"
