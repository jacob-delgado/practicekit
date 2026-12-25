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

# An older branch's project.pbxproj beside the committed project: xcrun
# xcodeproj can't read either, and the gate says how to remove it.
root="$(project leftover)"
printf '// !$*UTF8*$!\n{}\n' >"${root}/PracticeKit.xcodeproj/project.pbxproj"
expect fail "a project with an older branch's project.pbxproj beside it" \
  "scripts/remove-generated-project.sh removes it" "${root}"

# stand_in writes an xcrun that answers xcodeproj's target list with the
# table given, and its setting list as told: with nothing, or failing.
#   stand_in <name> <table> <setting list: empty|fails>
stand_in() {
  local bin="${workdir}/$1"
  mkdir -p "${bin}"
  printf '%s\n' "$2" >"${bin}/table"
  cat >"${bin}/xcrun" <<STAND_IN
#!/bin/bash
case "\$2 \$3" in
  "target list") cat "${bin}/table" ;;
  "setting list") [[ "$3" == empty ]] || { echo "Error: it broke" >&2; exit 1; } ;;
  *) exit 64 ;;
esac
STAND_IN
  chmod +x "${bin}/xcrun"
  printf '%s\n' "${bin}/xcrun"
}

readonly table='Name  Kind    Product Type
App   native  application'

expect_output fail "a table of targets laid out otherwise" "couldn't read the targets" \
  env TARGET_SETTINGS_ROOT="$(project relaid)" \
  XCRUN="$(stand_in relaid "${table/Kind/Type}" empty)" "${check}"
expect_output fail "a target whose settings xcodeproj can't list" "Error: it broke" \
  env TARGET_SETTINGS_ROOT="$(project unlisted)" \
  XCRUN="$(stand_in unlisted "${table}" fails)" "${check}"

expect_output 2 "an argument" "Usage:" "${check}" extra

finish_tests
