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

# eject_leftover ejects the image if a failed case or a stopped run left it
# mounted. diskutil makes the mount point as it mounts and removes it as it
# ejects, so a mount point still there is a mount.
eject_leftover() {
  if [[ -d "${mount}" ]] && ! diskutil eject "${mount}" >/dev/null; then
    echo "make-dmg_test: could not eject ${mount}" >&2
  fi
}
# In place of the harness's trap, whose rm alone would fail on the mounted,
# read-only volume and leave the image attached.
trap 'eject_leftover; rm -rf "${workdir}"' EXIT

readonly app="${workdir}/PracticeKit.app"
mkdir -p "${app}/Contents/MacOS"
printf '#!/bin/sh\n' >"${app}/Contents/MacOS/PracticeKit"
chmod +x "${app}/Contents/MacOS/PracticeKit"
# Signed ad hoc, as a release is, so the image is seen to keep the signature.
codesign --sign - "${app}"

# mounted runs a command with the image attached read-only at ${mount}, then
# ejects it. It fails when the command does, or when the eject does: a volume
# left mounted would hold the next case's attach.
#   mounted <command> [arg...]
mounted() {
  diskutil image attach --readOnly --nobrowse --mountPoint "${mount}" "${dmg}" >/dev/null || return
  local status=0
  "$@" || status=$?
  if ! diskutil eject "${mount}" >/dev/null; then
    echo "mounted: could not eject ${mount}" >&2
    return 1
  fi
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
# plist output, which is meant for programs where its prose is not. Run
# mounted: on an image not yet attached, diskutil attaches and ejects it on
# its own terms.
image_format() {
  diskutil image info --plist "${dmg}" | plutil -extract "Image Format" raw -o - -
}

# make_image makes the image, and fails if anything the script printed, on
# either stream, in any case, calls a tool deprecated: such a tool works only
# until the macOS that removes it, and says so first.
make_image() {
  local printed status=0
  printed="$(bash "${script}" "${app}" "${dmg}" "PracticeKit 1.0.0" 2>&1)" || status=$?
  printf '%s\n' "${printed}"
  if grep -qi deprecated <<<"${printed}"; then
    echo "make_image: the script ran a deprecated tool" >&2
    return 1
  fi
  return "${status}"
}

expect_exit pass "makes the image with nothing deprecated" make_image
expect_output pass "read-only and zlib-compressed (UDZO)" "UDZO" mounted image_format
expect_output pass "an APFS volume named for the release" "apfs PracticeKit 1.0.0" mounted volume
expect_exit pass "the app, still signed, and the Applications link are in it" \
  mounted holds_signed_app_and_link
expect_output 2 "no app" "Usage:" bash "${script}" "${workdir}/Missing.app" "${workdir}/x.dmg" "X"

finish_tests
