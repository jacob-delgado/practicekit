#!/usr/bin/env bash
#
# Write the list of Swift files the Lint target's phase may read in Xcode's
# script sandbox (scripts/lint-build-phase.sh), before Xcode plans a build:
# the PracticeKit scheme's build pre-action runs it, so ⌘B, the Xcode MCP's
# BuildProject and xcodebuild lint a Swift file added since the last build.
#
# Usage:
#   scripts/write-lint-file-list.sh <file list>
#
# The files are those just lint-format lints (tracked, but not spike code or
# vendored sources) and new ones git doesn't ignore, each as $(SRCROOT)/path,
# which Xcode resolves. The list is replaced only when it changes: a file
# list with a new time makes Xcode plan the whole build again.
set -euo pipefail

usage() {
  sed -n '8,9p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

if (($# != 1)); then
  usage
  exit 2
fi

readonly list="$1"
cd "$(dirname "${BASH_SOURCE[0]}")/.."
mkdir -p "$(dirname "${list}")"
new="$(mktemp "${list}.XXXXXX")"
readonly new
trap 'rm -f "${new}"' EXIT

# A file deleted but not yet staged is still in git's index: left out.
git ls-files --cached --others --exclude-standard -- '*.swift' \
  ':!:spikes/*' ':!:*ThirdParty/*' | while IFS= read -r file; do
  if [[ -e "${file}" ]]; then
    # shellcheck disable=SC2016 # Xcode's $(SRCROOT), written as it is
    printf '$(SRCROOT)/%s\n' "${file}"
  fi
done >"${new}"

if ! cmp -s "${new}" "${list}"; then
  mv "${new}" "${list}"
fi
