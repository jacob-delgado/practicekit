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
# Its progress goes to stdout, dropped; an error stays on stderr, to say why.
# -quiet would close both, leaving a failure only its exit status.
hdiutil create -volname "${volume}" -srcfolder "${staging}" -fs HFS+ -format UDZO \
  -imagekey zlib-level=9 "${dmg}" >/dev/null
echo "make-dmg: ${dmg}"
