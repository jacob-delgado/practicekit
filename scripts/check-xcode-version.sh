#!/usr/bin/env bash
#
# Fail if the selected Xcode is not the version pinned in .xcode-version.
#
# Usage:
#   scripts/check-xcode-version.sh
#
# mise pins every other tool, but it cannot install Xcode, so its version is
# pinned in .xcode-version and checked here: locally by `task lint`, and in CI
# right after the runner selects an Xcode, so a runner image update cannot
# silently change the compiler, SDK or swift-format the gates run with.
set -euo pipefail

# Seams for the test: the repository root and the xcodebuild to ask.
root="${XCODE_VERSION_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
readonly root
readonly xcodebuild="${XCODEBUILD:-xcodebuild}"

if [[ ! -f "${root}/.xcode-version" ]]; then
  echo "check-xcode-version: no .xcode-version at ${root}" >&2
  exit 2
fi
pinned="$(tr -d '[:space:]' <"${root}/.xcode-version")"

if ! output="$("${xcodebuild}" -version 2>/dev/null)"; then
  echo "check-xcode-version: could not run ${xcodebuild} -version; is Xcode installed and selected?" >&2
  exit 2
fi
selected="$(awk 'NR == 1 && $1 == "Xcode" { print $2 }' <<<"${output}")"

if [[ -z "${selected}" ]]; then
  echo "check-xcode-version: could not read a version from: ${output%%$'\n'*}" >&2
  exit 2
fi

if [[ "${selected}" != "${pinned}" ]]; then
  echo "check-xcode-version: Xcode ${selected} is selected, but .xcode-version pins ${pinned}." >&2
  echo "  Select it with: sudo xcode-select -s /Applications/Xcode_${pinned}.app" >&2
  echo "  Or, to move the pin, update .xcode-version in its own build: commit." >&2
  exit 1
fi
echo "check-xcode-version: Xcode ${selected} matches .xcode-version."
