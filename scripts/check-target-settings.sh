#!/usr/bin/env bash
#
# Fail when a target of PracticeKit.xcodeproj sets what the project sets
# once: the version, the build number, the deployment target or the Swift
# version.
#
# Usage:
#   scripts/check-target-settings.sh
#
# A target's own value overrides the project's. Xcode's target templates
# write all four (XcodeNewTarget: version 1.0, build 1, the newest macOS,
# Swift 5), so a target added that way would build in Swift 5 mode, for a
# macOS newer than CI's, under a version release-please never bumps. The
# version lives in App/Version.xcconfig, so the project sets none either: a
# project's setting overrides the file it is based on. It reads the
# project's own settings with xcrun xcodeproj, raw, as the project file
# holds them.
#
# Seam for the test: TARGET_SETTINGS_ROOT, the folder holding the project.
set -euo pipefail

usage() {
  sed -n '7,8p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

if (($# != 0)); then
  usage
  exit 2
fi

cd "${TARGET_SETTINGS_ROOT:-$(dirname "${BASH_SOURCE[0]}")/..}"
readonly project=PracticeKit.xcodeproj
readonly settings='MARKETING_VERSION|CURRENT_PROJECT_VERSION|MACOSX_DEPLOYMENT_TARGET|SWIFT_VERSION'

# targets prints each target's name, read from the columns of xcodeproj's
# table, so a name may hold spaces.
targets() {
  xcrun xcodeproj target list --project "${project}" | awk '
    NR == 1 { width = index($0, "Kind") - 1; next }
    { name = substr($0, 1, width); sub(/ +$/, "", name); print name }'
}

# set_here prints the settings of those checked that a target, or with no
# target the project, sets in any configuration.
#   set_here [--target <target>]
set_here() {
  xcrun xcodeproj setting list --project "${project}" "$@" \
    | sed -n -E "s/^[[:space:]]+(${settings}) \\(.*/\\1/p" | sort -u
}

found=0
count=0
while IFS= read -r target; do
  count=$((count + 1))
  while IFS= read -r setting; do
    echo "${target} sets ${setting}: the project sets it once, so unset it on the target" >&2
    found=$((found + 1))
  done < <(set_here --target "${target}")
done < <(targets)

if ((count == 0)); then
  echo "check-target-settings: found no targets in ${project}, so nothing was checked" >&2
  exit 1
fi

project_settings="$(set_here)"
readonly project_settings
if grep -q -x MARKETING_VERSION <<<"${project_settings}"; then
  echo "the project sets MARKETING_VERSION: App/Version.xcconfig holds the version, so unset it" >&2
  found=$((found + 1))
fi

if ((found > 0)); then
  echo "check-target-settings: ${found} setting(s) set where the project's should hold" >&2
  exit 1
fi
echo "check-target-settings: none of ${count} targets sets the version, the deployment target or the Swift version"
