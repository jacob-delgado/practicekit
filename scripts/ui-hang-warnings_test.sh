#!/usr/bin/env bash
#
# Tests for ui-hang-warnings.sh: a hung app's sample says a UI test hung,
# naming the artifact; an empty or missing folder says nothing; and anything
# but a folder and an artifact is refused with the usage.
#
# Usage:
#   scripts/ui-hang-warnings_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly warnings="${here}/ui-hang-warnings.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# expect_silence runs the script and wants it to pass, printing nothing.
#   expect_silence <name> <arg>...
expect_silence() {
  local name="$1"
  shift
  run_case "${warnings}" "$@"
  if ((case_status != 0)) || [[ -s "${case_output}" ]]; then
    fail_case "${name}" "want a pass that prints nothing, got exit ${case_status}:"
    show_output
  fi
}

# samples makes a hang samples folder holding the files named.
#   samples <name> [file...]
samples() {
  local folder="${workdir}/$1" file
  shift
  mkdir -p "${folder}"
  for file in "$@"; do
    printf 'sampled\n' >"${folder}/${file}"
  done
  printf '%s\n' "${folder}"
}

readonly artifact="ui-hang-samples-2-attempt-1"

hung="$(samples hung PracticeKit-123.txt PracticeKit-123.png)"
expect_output pass "a hung app's sample says a UI test hung, and where" \
  "::warning::A UI test hung: ${artifact} has where." "${warnings}" "${hung}" "${artifact}"

expect_silence "an empty folder says nothing" "$(samples empty)" "${artifact}"
expect_silence "a missing folder says nothing" "${workdir}/missing" "${artifact}"

expect_output 2 "a folder alone is refused with the usage" "Usage:" "${warnings}" "${hung}"
expect_output 2 "nothing is refused with the usage" "Usage:" "${warnings}"

finish_tests
