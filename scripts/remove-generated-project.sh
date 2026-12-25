#!/usr/bin/env bash
#
# Remove what an older branch's `just gen` wrote into the project, beside
# the committed one: Xcode, xcodebuild and the Xcode MCP refuse a project
# holding both project.xcproj and project.pbxproj ("multiple project
# definition files"), until the old one is deleted.
#
# Usage:
#   scripts/remove-generated-project.sh [<project>]
#
# It removes <project>/project.pbxproj and <project>/swift-files.xcfilelist
# when <project>/project.xcproj is there and git tracks neither, and says
# so. <project> is PracticeKit.xcodeproj by default. The justfile's recipes
# that build or open the project run it first.
set -euo pipefail

usage() {
  sed -n '8,9p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

if (($# > 1)); then
  usage
  exit 2
fi

cd "$(dirname "${BASH_SOURCE[0]}")/.."
readonly project="${1:-PracticeKit.xcodeproj}"

[[ -e "${project}/project.xcproj" ]] || exit 0

for file in project.pbxproj swift-files.xcfilelist; do
  path="${project}/${file}"
  [[ -e "${path}" ]] || continue
  if git ls-files --error-unmatch -- "${path}" >/dev/null 2>&1; then
    continue
  fi
  rm -f -- "${path}"
  echo "removed ${path}, which an older branch's just gen wrote: Xcode refuses the project while it is there"
done
