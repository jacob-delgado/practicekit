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

mkdir -p "${workdir}/empty/codecov" "${workdir}/noprofile"
touch "${workdir}/empty/codecov/default.profdata"

expect_exit 2 "no products directory given" "${script}"
expect_output 2 "a directory with no coverage profile" "no ${workdir}/noprofile/codecov/default.profdata" \
  "${script}" "${workdir}/noprofile"
expect_output 2 "a profile but no test bundles" "no test bundles in ${workdir}/empty" \
  "${script}" "${workdir}/empty"

finish_tests
