#!/usr/bin/env bash
#
# Tests for make-dmg.sh: made without a deprecated tool, the image is a
# compressed APFS volume named for the release, holding the app, still signed,
# and a link to /Applications.
#
# Usage:
#   scripts/release/make-dmg_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/make-dmg.sh"

# shellcheck source=../lib/testing.sh
source "${here}/../lib/testing.sh"

readonly dmg="${workdir}/PracticeKit.dmg" mount="${workdir}/mount"

app="${workdir}/PracticeKit.app"
mkdir -p "${app}/Contents/MacOS"
printf '#!/bin/sh\n' >"${app}/Contents/MacOS/PracticeKit"
chmod +x "${app}/Contents/MacOS/PracticeKit"
# Signed ad hoc, as a release is, so the image is seen to keep the signature.
codesign --sign - "${app}"

# mounted runs a command with the image attached read-only at ${mount}, then
# ejects it, keeping the command's status.
#   mounted <command> [arg...]
mounted() {
  diskutil image attach --readOnly --nobrowse --mountPoint "${mount}" "${dmg}" >/dev/null || return
  local status=0
  "$@" || status=$?
  diskutil eject "${mount}" >/dev/null
  return "${status}"
}

# holds_signed_app_and_link says whether the mounted image holds the app, its
# signature intact, and the Applications link.
holds_signed_app_and_link() {
  codesign --verify --strict "${mount}/PracticeKit.app" \
    && [[ -x "${mount}/PracticeKit.app/Contents/MacOS/PracticeKit" ]] \
    && [[ "$(readlink "${mount}/Applications")" == /Applications ]]
}

# volume prints the mounted volume's file system and name.
volume() {
  local info
  info="$(diskutil info -plist "${mount}")"
  printf '%s %s\n' "$(plutil -extract FilesystemType raw -o - - <<<"${info}")" \
    "$(plutil -extract VolumeName raw -o - - <<<"${info}")"
}

# image_format prints the image's format as diskutil names it, read from its
# plist output, which is meant for programs where its prose is not.
image_format() {
  diskutil image info --plist "${dmg}" | plutil -extract "Image Format" raw -o - -
}

expect_exit pass "makes the image" bash "${script}" "${app}" "${dmg}" "PracticeKit 1.0.0"

# A deprecated tool works only until the macOS that removes it, and says so
# in its output first.
count_case
if [[ "$(<"${case_output}")" == *deprecated* ]]; then
  fail_case "nothing deprecated" "the image was made with a deprecated tool:"
  show_output
fi

expect_output pass "read-only and zlib-compressed (UDZO)" "UDZO" image_format
expect_output pass "an APFS volume named for the release" "apfs PracticeKit 1.0.0" mounted volume
expect_exit pass "the app, still signed, and the Applications link are in it" \
  mounted holds_signed_app_and_link
expect_exit 2 "no app" bash "${script}" "${workdir}/Missing.app" "${workdir}/x.dmg" "X"

finish_tests
