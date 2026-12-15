#!/usr/bin/env bash
#
# Make the disk image people download: the app beside a link to
# /Applications, so installing is dragging one onto the other.
#
# Usage:
#   scripts/release/make-dmg.sh <app> <dmg> <volume-name>
set -euo pipefail

if [[ $# -ne 3 || ! -d "$1" ]]; then
  sed -n '3,7p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
fi
readonly app="$1" dmg="$2" volume="$3"

staging="$(mktemp -d)"
trap 'rm -rf "${staging}"' EXIT
# ditto keeps the app's symbolic links, extended attributes and signature.
ditto "${app}" "${staging}/$(basename "${app}")"
ln -s /Applications "${staging}/Applications"
rm -f "${dmg}"
# From a folder, diskutil makes an APFS volume, which every Mac that runs the
# app reads. It takes no zlib level, yet its UDZO comes out smaller than
# hdiutil's at level 9. Its "created" line goes to stdout, dropped for the one
# below; its progress and any error go to stderr, kept, so a failure says why.
diskutil image create from --format UDZO --volumeName "${volume}" "${staging}" "${dmg}" >/dev/null
echo "make-dmg: ${dmg}"
