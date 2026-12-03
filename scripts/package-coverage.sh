#!/usr/bin/env bash
#
# Print the package's coverage report as llvm-cov JSON, from every test bundle.
#
# Usage:
#   scripts/package-coverage.sh <products-dir>
#
# <products-dir> is where `swift test --enable-code-coverage` left its test
# bundles and codecov/default.profdata (.build/out/Products/Debug). SwiftPM's
# own report (`swift test --show-codecov-path`) reads only the first test
# bundle, so it measured a fraction of the package; this one passes every
# bundle's binary to llvm-cov, so every module the tests run is counted.
set -euo pipefail

if [[ $# -ne 1 ]]; then
  sed -n '3,6p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
fi
readonly products="$1"
readonly profile="${products}/codecov/default.profdata"

if [[ ! -f "${profile}" ]]; then
  echo "package-coverage: no ${profile}; run swift test --enable-code-coverage first" >&2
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
