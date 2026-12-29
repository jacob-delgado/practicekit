#!/usr/bin/env bash
#
# Tests for package-coverage.sh: the ways it refuses to run. Measuring real
# coverage needs real test bundles, which `just test-cover` exercises.
#
# Usage:
#   scripts/package-coverage_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/package-coverage.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

mkdir -p "${workdir}/empty" "${workdir}/profile"
touch "${workdir}/profile/Coverage.profdata"

expect_output 2 "nothing given" "<products-dir> <profile>" "${script}"
expect_output 2 "no profile given" "<products-dir> <profile>" "${script}" "${workdir}/empty"
expect_output 2 "a profile that isn't there" "no coverage profile ${workdir}/profile/missing.profdata" \
  "${script}" "${workdir}/empty" "${workdir}/profile/missing.profdata"
expect_output 2 "a profile but no test bundles" "no test bundles in ${workdir}/empty" \
  "${script}" "${workdir}/empty" "${workdir}/profile/Coverage.profdata"

finish_tests
