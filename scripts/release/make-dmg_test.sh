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

# Notes a passing case would hide: what a case prints is shown only when it
# fails.
exec 3>&2

# A volume just mounted is often busy a moment, Spotlight or the file system
# still reading it, and under load it failed to eject at once (2026-12-23).
readonly eject_tries=5
eject_wait=1
# What ejects: diskutil, or a case's stand-in for it.
ejector=diskutil

# eject ejects the image mounted at ${mount}, trying again ${eject_wait}s
# apart while it is busy, and forcing it on the last try only. It says which
# try ejected it when the first didn't, so a volume slow to let go still
# shows in a passing run.
eject() {
  local try
  for ((try = 1; try < eject_tries; try++)); do
    if "${ejector}" eject "${mount}" >/dev/null 2>&1; then
      ((try == 1)) || echo "eject: ejected ${mount} on try ${try} of ${eject_tries}" >&3
      return 0
    fi
    sleep "${eject_wait}"
  done
  if ! "${ejector}" eject force "${mount}" >/dev/null; then
    echo "eject: could not eject ${mount}, even forced on try ${eject_tries}" >&2
    return 1
  fi
  echo "eject: ejected ${mount} on try ${eject_tries} of ${eject_tries}, forced" >&3
}

# eject_leftover ejects the image if a failed case or a stopped run left it
# mounted. diskutil makes the mount point as it mounts and removes it as it
# ejects, so a mount point still there is a mount.
# shellcheck disable=SC2310 # eject says why it failed, and the trap goes on
eject_leftover() {
  if [[ -d "${mount}" ]]; then
    eject || true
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
# shellcheck disable=SC2310 # eject says why it failed
mounted() {
  diskutil image attach --readOnly --nobrowse --mountPoint "${mount}" "${dmg}" >/dev/null || return
  local status=0
  "$@" || status=$?
  eject || return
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

# busy_diskutil stands in for diskutil on a volume busy until the try
# ${ejects_on}, keeping each call in ${calls}.
busy_diskutil() {
  echo "diskutil $*" >>"${calls}"
  (($(wc -l <"${calls}") >= ejects_on))
}

# busy_volume ejects a volume busy until its try <n>, with no wait between
# tries, and prints the calls it took. Run as a case, in a subshell, which
# keeps the stand-in and the notes on the case's own output.
#   busy_volume <n>
# shellcheck disable=SC2310 # eject says why it failed
busy_volume() {
  local status=0
  ejects_on="$1" calls="${workdir}/.testing/diskutil-calls"
  : >"${calls}"
  exec 3>&1
  ejector=busy_diskutil eject_wait=0
  eject || status=$?
  cat "${calls}"
  return "${status}"
}

expect_output pass "a volume busy at first is ejected on a later try, which it names" \
  "ejected ${mount} on try 3 of 5" busy_volume 3
expect_output pass "forced on the last try only" "diskutil eject ${mount}
diskutil eject ${mount}
diskutil eject ${mount}
diskutil eject ${mount}
diskutil eject force ${mount}" busy_volume 5
expect_output fail "a volume that won't eject even forced fails, saying so" \
  "could not eject ${mount}" busy_volume 6

finish_tests
