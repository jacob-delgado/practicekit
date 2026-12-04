#!/usr/bin/env bash
#
# Renders the app icon's master SVG (App/Artwork/AppIcon.svg) into
# the asset catalog's AppIcon set: every size macOS asks for, 16 to 1024
# pixels. Run it after changing the SVG, and commit both.
#
# Usage:
#   scripts/make-app-icon.sh [svg] [appiconset]
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "${here}/.." && pwd)"
svg="${1:-${root}/App/Artwork/AppIcon.svg}"
set_dir="${2:-${root}/App/Resources/Assets.xcassets/AppIcon.appiconset}"

mkdir -p "${set_dir}"
images=()
for points in 16 32 128 256 512; do
  for scale in 1 2; do
    pixels=$((points * scale))
    file="icon_${points}x${points}@${scale}x.png"
    swift "${here}/render-svg.swift" "${svg}" "${set_dir}/${file}" "${pixels}"
    images+=("{ \"filename\" : \"${file}\", \"idiom\" : \"mac\", \"scale\" : \"${scale}x\", \"size\" : \"${points}x${points}\" }")
  done
done

{
  printf '{\n  "images" : [\n'
  last=$((${#images[@]} - 1))
  for i in "${!images[@]}"; do
    separator=","
    ((i == last)) && separator=""
    printf '    %s%s\n' "${images[i]}" "${separator}"
  done
  printf '  ],\n  "info" : { "author" : "xcode", "version" : 1 }\n}\n'
} >"${set_dir}/Contents.json"
echo "make-app-icon: ${#images[@]} images in ${set_dir}"
