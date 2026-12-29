#!/usr/bin/env bash
#
# Tests for ui-hang-warnings.sh: a hung app's sample says a UI test hung,
# naming the artifact, and so does its picture where the sample failed;
# the window server's spindump alone says where it is,
# and not that a test hung; both say both; an empty or missing folder says
# nothing; and anything but a folder and an artifact is refused with the
# usage.
#
# Usage:
#   scripts/ui-hang-warnings_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly warnings="${here}/ui-hang-warnings.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# expect_lacks runs the script and wants it to pass without printing a text.
#   expect_lacks <name> <text> <arg>...
expect_lacks() {
  local name="$1" text="$2"
  shift 2
  run_case "${warnings}" "$@"
  if ((case_status != 0)) || [[ "$(<"${case_output}")" == *"${text}"* ]]; then
    fail_case "${name}" "want a pass without '${text}', got exit ${case_status}:"
    show_output
  fi
}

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

pictured="$(samples pictured PracticeKit-123.png)"
expect_output pass "a hung app pictured, its sample failed, says a UI test hung" \
  "::warning::A UI test hung: ${artifact} has the screen as it hung." \
  "${warnings}" "${pictured}" "${artifact}"

spindump="$(samples spindump window-server-spindump.txt)"
expect_lacks "the window server's spindump alone says no UI test hung" \
  "A UI test hung" "${spindump}" "${artifact}"
expect_output pass "the window server's spindump says where it is" \
  "::warning::The window server's spindump is in ${artifact}." \
  "${warnings}" "${spindump}" "${artifact}"

both="$(samples both PracticeKit-123.txt window-server-spindump.txt)"
expect_output pass "a hung app beside the spindump says a UI test hung" \
  "::warning::A UI test hung: ${artifact} has where." "${warnings}" "${both}" "${artifact}"
expect_output pass "and says where the spindump is" \
  "::warning::The window server's spindump is in ${artifact}." "${warnings}" "${both}" "${artifact}"

expect_silence "an empty folder says nothing" "$(samples empty)" "${artifact}"
expect_silence "a missing folder says nothing" "${workdir}/missing" "${artifact}"

expect_output 2 "a folder alone is refused with the usage" "Usage:" "${warnings}" "${hung}"
expect_output 2 "nothing is refused with the usage" "Usage:" "${warnings}"

finish_tests
