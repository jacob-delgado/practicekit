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
# A project xcodeproj can't read, or a table of targets it can't make out,
# fails the gate, as nothing was checked.
#
# Seams for the test: TARGET_SETTINGS_ROOT, the folder holding the project,
# and XCRUN, the xcrun to ask.
set -euo pipefail

usage() {
  sed -n '7,8p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

if (($# != 0)); then
  usage
  exit 2
fi

cd "${TARGET_SETTINGS_ROOT:-$(dirname "${BASH_SOURCE[0]}")/..}"
readonly project=PracticeKit.xcodeproj xcrun="${XCRUN:-xcrun}"
readonly settings='MARKETING_VERSION|CURRENT_PROJECT_VERSION|MACOSX_DEPLOYMENT_TARGET|SWIFT_VERSION'

# xcodeproj prints what xcrun xcodeproj says of the project, or says why it
# couldn't and fails.
#   xcodeproj <command...>
xcodeproj() {
  local output
  if ! output="$("${xcrun}" xcodeproj "$@" --project "${project}" 2>&1)"; then
    echo "check-target-settings: xcrun xcodeproj couldn't read ${project}, so nothing was checked:" >&2
    printf '%s\n' "${output}" >&2
    if [[ -e "${project}/project.pbxproj" && -e "${project}/project.xcproj" ]]; then
      echo "an older branch's just gen left project.pbxproj beside project.xcproj: scripts/remove-generated-project.sh removes it" >&2
    fi
    return 1
  fi
  printf '%s\n' "${output}"
}

# target_names prints each target's name from xcodeproj's table, read by
# its columns, so a name may hold spaces; a table laid out otherwise fails.
#   target_names <table>
target_names() {
  local header
  [[ "$1" != "(no targets)" ]] || return 0
  header="$(head -1 <<<"$1")"
  if [[ ! "${header}" =~ ^Name\ +Kind\ + ]]; then
    echo "check-target-settings: couldn't read the targets in xcodeproj's table, which begins: ${header}" >&2
    return 1
  fi
  awk '
    NR == 1 { width = index($0, "Kind") - 1; next }
    { name = substr($0, 1, width); sub(/ +$/, "", name); print name }' <<<"$1"
}

# checked prints the settings checked that a settings listing holds.
#   checked <listing>
checked() {
  sed -n -E "s/^[[:space:]]+(${settings}) \\(.*/\\1/p" <<<"$1" | sort -u
}

found=0
count=0
table="$(xcodeproj target list)"
names="$(target_names "${table}")"
readonly table names
while IFS= read -r target; do
  [[ -n "${target}" ]] || continue
  count=$((count + 1))
  listing="$(xcodeproj setting list --target "${target}")"
  while IFS= read -r setting; do
    [[ -n "${setting}" ]] || continue
    echo "${target} sets ${setting}: the project sets it once, so unset it on the target" >&2
    found=$((found + 1))
  done <<<"$(checked "${listing}")"
done <<<"${names}"

if ((count == 0)); then
  echo "check-target-settings: found no targets in ${project}, so nothing was checked" >&2
  exit 1
fi

project_listing="$(xcodeproj setting list)"
project_settings="$(checked "${project_listing}")"
readonly project_listing project_settings
if grep -q -x MARKETING_VERSION <<<"${project_settings}"; then
  echo "the project sets MARKETING_VERSION: App/Version.xcconfig holds the version, so unset it" >&2
  found=$((found + 1))
fi

if ((found > 0)); then
  echo "check-target-settings: ${found} setting(s) set where the project's should hold" >&2
  exit 1
fi
echo "check-target-settings: none of ${count} targets sets the version, the deployment target or the Swift version"
