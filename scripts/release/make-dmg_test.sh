#!/usr/bin/env bash
#
# Tests for make-dmg.sh: the image holds the app and a link to /Applications.
#
# Usage:
#   scripts/release/make-dmg_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/make-dmg.sh"

# shellcheck source=../lib/testing.sh
source "${here}/../lib/testing.sh"

app="${workdir}/PracticeKit.app"
mkdir -p "${app}/Contents/MacOS"
printf '#!/bin/sh\n' >"${app}/Contents/MacOS/PracticeKit"
chmod +x "${app}/Contents/MacOS/PracticeKit"

# Whether the image mounts with the app and the Applications link in it.
holds_app_and_link() {
  local mount="${workdir}/mount"
  mkdir -p "${mount}"
  hdiutil attach -nobrowse -readonly -mountpoint "${mount}" "${workdir}/PracticeKit.dmg" >/dev/null
  local found=0
  if [[ -x "${mount}/PracticeKit.app/Contents/MacOS/PracticeKit" &&
    "$(readlink "${mount}/Applications")" == /Applications ]]; then
    found=1
  fi
  hdiutil detach "${mount}" >/dev/null
  ((found == 1))
}

expect_exit pass "makes the image" \
  bash "${script}" "${app}" "${workdir}/PracticeKit.dmg" "PracticeKit 1.0.0"
expect_exit pass "the app and the Applications link are in it" holds_app_and_link
expect_exit 2 "no app" bash "${script}" "${workdir}/Missing.app" "${workdir}/x.dmg" "X"

finish_tests
