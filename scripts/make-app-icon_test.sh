#!/usr/bin/env bash
#
# Tests for make-app-icon.sh: it renders every size macOS asks for, at the
# right pixel sizes, transparent outside the icon, with a matching
# Contents.json.
#
# Usage:
#   scripts/make-app-icon_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly make="${here}/make-app-icon.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# A small icon: a purple square inset from a transparent edge.
cat >"${workdir}/icon.svg" <<'SVG'
<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
  <rect x="100" y="100" width="824" height="824" rx="185" fill="#3B1466"/>
</svg>
SVG
set_dir="${workdir}/AppIcon.appiconset"
"${make}" "${workdir}/icon.svg" "${set_dir}" >/dev/null

# Each file's pixel width, read once.
w16="$(sips -g pixelWidth "${set_dir}/icon_16x16@1x.png" | awk '/pixelWidth/ {print $2}')"
w16x2="$(sips -g pixelWidth "${set_dir}/icon_16x16@2x.png" | awk '/pixelWidth/ {print $2}')"
w512x2="$(sips -g pixelWidth "${set_dir}/icon_512x512@2x.png" | awk '/pixelWidth/ {print $2}')"
listed="$(grep -c '"filename"' "${set_dir}/Contents.json")"
files="$(find "${set_dir}" -name '*.png' | wc -l | tr -d ' ')"
# The corner is outside the rounded square: it must stay transparent.
cat >"${workdir}/alpha.swift" <<'SWIFT'
import AppKit
let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
print(NSBitmapImageRep(data: data)?.colorAt(x: 4, y: 4)?.alphaComponent ?? -1)
SWIFT
corner="$(swift "${workdir}/alpha.swift" "${set_dir}/icon_512x512@2x.png")"

every_size() {
  [[ "${w16} ${w16x2} ${w512x2}" == "16 32 1024" ]]
}

ten_images_listed() {
  [[ "${listed} ${files}" == "10 10" ]]
}

transparent_corner() {
  [[ "${corner}" == 0 || "${corner}" == 0.0 ]]
}

expect_exit pass "every size at its pixel size" every_size
expect_exit pass "ten images, all listed in Contents.json" ten_images_listed
expect_exit pass "transparent outside the icon" transparent_corner

finish_tests
