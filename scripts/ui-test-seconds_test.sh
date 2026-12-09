#!/usr/bin/env bash
#
# Tests for ui-test-seconds.sh: each class's seconds from its tests, rounded
# and sorted by class, a class in two bundles taking the last, and nothing
# measured, a bundle that can't be read or no bundle failing.
#
# Usage:
#   scripts/ui-test-seconds_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly measure="${here}/ui-test-seconds.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# A stand-in for xcresulttool: prints the JSON kept beside the bundle named
# by --path, or fails as an unreadable bundle does.
tool="${workdir}/xcresulttool"
cat >"${tool}" <<'TOOL'
#!/usr/bin/env bash
set -euo pipefail
while (($# > 0)); do
  if [[ "$1" == --path ]]; then cat "$2.json" && exit 0; fi
  shift
done
exit 1
TOOL
chmod +x "${tool}"
readonly tool

# bundle writes a bundle's test tree: a suite of tests per "<class> <seconds>..."
# argument, under the plan and the UI test bundle as xcresulttool nests them.
#   bundle <name> <suite>...
bundle() {
  local name="$1" suites="" suite class seconds cases
  shift
  for suite in "$@"; do
    read -r class seconds <<<"${suite}"
    cases=""
    for second in ${seconds}; do
      cases+="${cases:+,}{\"nodeType\":\"Test Case\",\"name\":\"test${second}()\",\"durationInSeconds\":${second}}"
    done
    suites+="${suites:+,}{\"nodeType\":\"Test Suite\",\"name\":\"${class}\",\"children\":[${cases}]}"
  done
  printf '{"testNodes":[{"nodeType":"Test Plan","name":"PracticeKit","children":[{"nodeType":"UI test bundle","name":"PracticeKitUITests","children":[%s]}]}]}\n' \
    "${suites}" >"${workdir}/${name}.json"
  printf '%s\n' "${workdir}/${name}"
}

# measure runs the script with the stand-in tool.
#   measure <bundle>...
measure() {
  XCRESULTTOOL="${tool}" "${measure}" "$@"
}

one="$(bundle one "TunerUITests 10.4 20.3" "LoopUITests 5.6")"
expect_output pass "each class's tests added, rounded, by class" "6 LoopUITests
31 TunerUITests" measure "${one}"

two="$(bundle two "LoopUITests 40")"
expect_output pass "a class in two bundles takes the last" "40 LoopUITests
31 TunerUITests" measure "${one}" "${two}"

none="$(bundle none)"
expect_output fail "nothing measured" "measured no UI test classes" measure "${none}"
expect_output fail "a bundle that can't be read" "couldn't read" measure "${workdir}/missing"
expect_output fail "no bundle" "Usage" "${measure}"

finish_tests
