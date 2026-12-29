#!/usr/bin/env bash
#
# Tests for check-test-plan.sh, with a stand-in swift that prints a manifest.
#
# Usage:
#   scripts/check-test-plan_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly check="${here}/check-test-plan.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# fake_swift writes a stand-in whose `package dump-package` prints a manifest
# with a library target and the given test targets, and prints its path. A
# test target is PracticeKit's, or LAME's when given as Packages/LAME:<name>;
# the stand-in prints the manifest of the package its --package-path names.
#   fake_swift <name> [test-target...]
fake_swift() {
  local path="${workdir}/$1-swift" kit='{"name": "Library", "type": "regular"}'
  local lame="${kit}" target
  shift
  for target in "$@"; do
    case "${target}" in
      "${lame_package}:"*) lame+=", {\"name\": \"${target#*:}\", \"type\": \"test\"}" ;;
      *) kit+=", {\"name\": \"${target}\", \"type\": \"test\"}" ;;
    esac
  done
  printf '{"targets": [%s]}\n' "${kit}" >"${path}.kit.json"
  printf '{"targets": [%s]}\n' "${lame}" >"${path}.lame.json"
  printf "#!/usr/bin/env bash\ncase \"\$*\" in\n  *\"%s \"*) cat \"%s\" ;;\n  *) cat \"%s\" ;;\nesac\n" \
    "${lame_package}" "${path}.lame.json" "${path}.kit.json" >"${path}"
  chmod +x "${path}"
  printf '%s\n' "${path}"
}

# plan_entries prints a plan's testTargets members, one a target, given as
# container-path:identifier. A `|` and JSON members after a target add them
# to its entry, as Xcode writes a target's options.
#   plan_entries [container:identifier[|members]...]
plan_entries() {
  local entries="" entry target members
  for entry in "$@"; do
    target="${entry%%|*}"
    members=""
    [[ "${entry}" == *"|"* ]] && members=", ${entry#*|}"
    [[ -n "${entries}" ]] && entries+=","
    entries+="{\"target\": {\"containerPath\": \"container:${target%%:*}\","
    entries+=" \"identifier\": \"${target#*:}\", \"name\": \"${target#*:}\"}${members}}"
  done
  printf '%s\n' "${entries}"
}

# planned_root writes a TestPlans/Unit.xctestplan naming each target and
# prints the root. Its ThreadSanitizer.xctestplan runs the first target, if
# any, with the sanitizer on, unless sanitized writes another.
#   planned_root <name> [container:identifier[|members]...]
planned_root() {
  local dir="${workdir}/$1"
  shift
  mkdir -p "${dir}/TestPlans"
  printf '{"testTargets": [%s], "version": 1}\n' "$(plan_entries "$@")" \
    >"${dir}/TestPlans/Unit.xctestplan"
  sanitized "${dir}" '{"threadSanitizerEnabled": true}' ${1:+"${1%%|*}"} >/dev/null
  printf '%s\n' "${dir}"
}

# sanitized writes a root's TestPlans/ThreadSanitizer.xctestplan with the
# given default options, naming each target, and prints the root.
#   sanitized <root> <options-json> [container:identifier[|members]...]
sanitized() {
  local dir="$1" options="$2"
  shift 2
  printf '{"defaultOptions": %s, "testTargets": [%s], "version": 1}\n' \
    "${options}" "$(plan_entries "$@")" >"${dir}/TestPlans/ThreadSanitizer.xctestplan"
  printf '%s\n' "${dir}"
}

# expect runs the gate with a root and a swift.
#   expect <pass|fail> <name> <text> <root> <swift>
expect() {
  expect_output "$1" "$2" "$3" env TEST_PLAN_ROOT="$4" SWIFT="$5" "${check}"
}

readonly package="Packages/PracticeKit"
readonly lame_package="Packages/LAME"

expect pass "the plan runs every test target" "runs all 2 test targets" \
  "$(planned_root every "${package}:AudioTests" "${package}:TheoryTests")" \
  "$(fake_swift every AudioTests TheoryTests)"
expect pass "the plan runs every test target of both packages" "runs all 3 test targets" \
  "$(planned_root both "${package}:AudioTests" "${package}:TheoryTests" "${lame_package}:FFTTests")" \
  "$(fake_swift both AudioTests TheoryTests "${lame_package}:FFTTests")"
expect fail "a test target of LAME is left out" \
  "FFTTests is a test target of Packages/LAME that the Unit plan leaves out" \
  "$(planned_root lame-missing "${package}:AudioTests")" \
  "$(fake_swift lame-missing AudioTests "${lame_package}:FFTTests")"
expect fail "a test target of LAME planned as PracticeKit's" \
  "the Unit plan names FFTTests, which is no test target of Packages/PracticeKit" \
  "$(planned_root lame-as-kit "${package}:AudioTests" "${package}:FFTTests")" \
  "$(fake_swift lame-as-kit AudioTests "${lame_package}:FFTTests")"
expect fail "a test target is left out" \
  "TheoryTests is a test target of Packages/PracticeKit that the Unit plan leaves out" \
  "$(planned_root missing "${package}:AudioTests")" \
  "$(fake_swift missing AudioTests TheoryTests)"
expect fail "the plan names a test target the package no longer has" \
  "the Unit plan names GoneTests, which is no test target of Packages/PracticeKit" \
  "$(planned_root gone "${package}:AudioTests" "${package}:GoneTests")" \
  "$(fake_swift gone AudioTests)"
expect fail "the plan holds the UI tests" \
  "the Unit plan runs PracticeKitUITests from PracticeKit.xcodeproj" \
  "$(planned_root ui "${package}:AudioTests" "PracticeKit.xcodeproj:PracticeKitUITests")" \
  "$(fake_swift ui AudioTests)"
expect fail "a library target is no test target" \
  "the Unit plan names Library, which is no test target" \
  "$(planned_root library "${package}:AudioTests" "${package}:Library")" \
  "$(fake_swift library AudioTests)"
expect fail "the plan turns a test target off" \
  "the Unit plan turns off TheoryTests" \
  "$(planned_root off "${package}:AudioTests" "${package}:TheoryTests|\"enabled\": false")" \
  "$(fake_swift off AudioTests TheoryTests)"
expect fail "the plan skips tests of a target" \
  "the Unit plan runs only part of TheoryTests" \
  "$(planned_root skipped "${package}:AudioTests" \
    "${package}:TheoryTests|\"skippedTests\": [\"ScaleTests/majorScale()\"]")" \
  "$(fake_swift skipped AudioTests TheoryTests)"
expect fail "the plan runs only the tests it selects of a target" \
  "the Unit plan runs only part of TheoryTests" \
  "$(planned_root selected "${package}:AudioTests" \
    "${package}:TheoryTests|\"selectedTests\": [\"ScaleTests/majorScale()\"]")" \
  "$(fake_swift selected AudioTests TheoryTests)"
expect fail "the plan leaves out the tests of a tag" \
  "the Unit plan runs only part of TheoryTests" \
  "$(planned_root tagged "${package}:AudioTests" \
    "${package}:TheoryTests|\"skippedTags\": {\"tags\": [\"slow\"]}")" \
  "$(fake_swift tagged AudioTests TheoryTests)"
expect pass "a target the plan runs in parallel is run whole" "runs all 2 test targets" \
  "$(planned_root parallel "${package}:AudioTests|\"parallelizable\": true" "${package}:TheoryTests")" \
  "$(fake_swift parallel AudioTests TheoryTests)"
expect fail "packages without test targets measure nothing" \
  "Packages/PracticeKit and Packages/LAME have no test targets" \
  "$(planned_root none)" "$(fake_swift none)"
expect fail "no plan" "no TestPlans/Unit.xctestplan" \
  "${workdir}" "$(fake_swift noplan AudioTests)"
expect fail "swift cannot read the manifest" "could not read the test targets of" \
  "$(planned_root broken "${package}:AudioTests")" "${workdir}/no-such-swift"

expect pass "the sanitizer's plan runs some test targets with it on" \
  "the ThreadSanitizer plan runs 1 of them under the Thread Sanitizer" \
  "$(planned_root sanitized "${package}:AudioTests" "${package}:TheoryTests")" \
  "$(fake_swift sanitized AudioTests TheoryTests)"
unsanitized="$(planned_root unsanitized "${package}:AudioTests")"
rm "${unsanitized}/TestPlans/ThreadSanitizer.xctestplan"
expect fail "no plan for the sanitizer" "no TestPlans/ThreadSanitizer.xctestplan" \
  "${unsanitized}" "$(fake_swift unsanitized AudioTests)"
expect fail "the sanitizer's plan leaves the sanitizer off" \
  "the ThreadSanitizer plan runs without the Thread Sanitizer" \
  "$(sanitized "$(planned_root sanitizer-off "${package}:AudioTests")" '{}' "${package}:AudioTests")" \
  "$(fake_swift sanitizer-off AudioTests)"
configured_off="$(planned_root configured-off "${package}:AudioTests")"
printf '%s\n' '{"configurations": [{"name": "Default", "options": {"threadSanitizerEnabled": false}}],
  "defaultOptions": {"threadSanitizerEnabled": true}, "testTargets": [
  {"target": {"containerPath": "container:Packages/PracticeKit", "identifier": "AudioTests",
  "name": "AudioTests"}}], "version": 1}' >"${configured_off}/TestPlans/ThreadSanitizer.xctestplan"
expect fail "a configuration of the sanitizer's plan turns it off" \
  "the ThreadSanitizer plan runs without the Thread Sanitizer" \
  "${configured_off}" "$(fake_swift configured-off AudioTests)"
expect fail "the sanitizer's plan names a test target the package no longer has" \
  "the ThreadSanitizer plan names GoneTests, which is no test target of Packages/PracticeKit" \
  "$(sanitized "$(planned_root sanitized-gone "${package}:AudioTests")" \
    '{"threadSanitizerEnabled": true}' "${package}:GoneTests")" \
  "$(fake_swift sanitized-gone AudioTests)"
expect fail "the sanitizer's plan skips tests of a target" \
  "the ThreadSanitizer plan runs only part of AudioTests" \
  "$(sanitized "$(planned_root sanitized-part "${package}:AudioTests")" \
    '{"threadSanitizerEnabled": true}' \
    "${package}:AudioTests|\"skippedTests\": [\"RingTests/wraps()\"]")" \
  "$(fake_swift sanitized-part AudioTests)"
expect fail "the sanitizer's plan names no test target" \
  "the ThreadSanitizer plan names no test target" \
  "$(sanitized "$(planned_root sanitized-none "${package}:AudioTests")" \
    '{"threadSanitizerEnabled": true}')" \
  "$(fake_swift sanitized-none AudioTests)"
expect_output 2 "an argument is refused, with the usage" "Usage:
  scripts/check-test-plan.sh" "${check}" extra

finish_tests
