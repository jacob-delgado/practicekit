#!/usr/bin/env bash
#
# Tests for check-target-settings.sh, on JSON projects xcrun xcodeproj
# makes.
#
# Usage:
#   scripts/check-target-settings_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly check="${here}/check-target-settings.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# The project every case starts from: an app target and a test target,
# and the project setting the Swift version, the deployment target and
# the build number once, as PracticeKit's does.
readonly template="${workdir}/template"
mkdir -p "${template}"
(
  cd "${template}"
  xcrun xcodeproj init PracticeKit.xcodeproj >/dev/null
  xcrun xcodeproj target add App --product-type com.apple.product-type.application >/dev/null
  xcrun xcodeproj target add "App Tests" --product-type com.apple.product-type.bundle.ui-testing >/dev/null
  for setting in SWIFT_VERSION=6.0 MACOSX_DEPLOYMENT_TARGET=27.0 CURRENT_PROJECT_VERSION=1; do
    xcrun xcodeproj setting set "${setting%%=*}" "${setting#*=}" >/dev/null
  done
)

# project copies the template to a root of its own and prints the root.
#   project <name>
project() {
  cp -R "${template}" "${workdir}/$1"
  printf '%s\n' "${workdir}/$1"
}

# on_target sets a setting on a target of a root's project.
#   on_target <root> <target> <key> <value> [--config <config>]
on_target() {
  (cd "$1" && xcrun xcodeproj setting set "$3" "$4" --target "$2" "${@:5}" >/dev/null)
}

# expect runs the gate on a root's project.
#   expect <pass|fail> <name> <text> <root>
expect() {
  expect_output "$1" "$2" "$3" env TARGET_SETTINGS_ROOT="$4" "${check}"
}

expect pass "targets that set none of them, the project setting them once" \
  "check-target-settings: none of 2 targets sets the version, the deployment target or the Swift version" \
  "$(project clean)"

for setting in MARKETING_VERSION=1.0 CURRENT_PROJECT_VERSION=1 MACOSX_DEPLOYMENT_TARGET=27.3 SWIFT_VERSION=5.0; do
  root="$(project "target-${setting%%=*}")"
  on_target "${root}" "App Tests" "${setting%%=*}" "${setting#*=}"
  expect fail "a target that sets ${setting%%=*}" \
    "App Tests sets ${setting%%=*}" "${root}"
done

root="$(project one-config)"
on_target "${root}" App SWIFT_VERSION 5.0 --config Debug
expect fail "a target that sets one for one configuration" \
  "App sets SWIFT_VERSION" "${root}"

root="$(project project-version)"
(cd "${root}" && xcrun xcodeproj setting set MARKETING_VERSION 1.0 >/dev/null)
expect fail "a version set for the whole project, over App/Version.xcconfig's" \
  "the project sets MARKETING_VERSION" "${root}"

none="${workdir}/none"
mkdir -p "${none}"
(cd "${none}" && xcrun xcodeproj init PracticeKit.xcodeproj >/dev/null)
expect fail "a project with no targets" "found no targets" "${none}"

expect_output 2 "an argument" "Usage:" "${check}" extra

finish_tests
