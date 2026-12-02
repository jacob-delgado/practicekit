#!/usr/bin/env bash
#
# Tests for check-xcode-version.sh, with a stand-in xcodebuild.
#
# Usage:
#   scripts/check-xcode-version_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly check="${here}/check-xcode-version.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# fake_xcodebuild writes a stand-in that prints the given version output, and
# prints its path.
#   fake_xcodebuild <name> <first-line>
fake_xcodebuild() {
  local path="${workdir}/$1-xcodebuild"
  printf '#!/usr/bin/env bash\nprintf "%%s\\nBuild version 27B52\\n" "%s"\n' "$2" >"${path}"
  chmod +x "${path}"
  printf '%s\n' "${path}"
}

# pinned_root writes a .xcode-version holding the version and prints the root.
#   pinned_root <name> <version>
pinned_root() {
  local dir="${workdir}/$1"
  mkdir -p "${dir}"
  printf '%s\n' "$2" >"${dir}/.xcode-version"
  printf '%s\n' "${dir}"
}

# expect runs the gate with a root and an xcodebuild.
#   expect <pass|fail> <name> <root> <xcodebuild>
expect() {
  expect_exit "$1" "$2" env XCODE_VERSION_ROOT="$3" XCODEBUILD="$4" "${check}"
}

expect pass "the pinned Xcode is selected" \
  "$(pinned_root match 27.2)" "$(fake_xcodebuild match 'Xcode 27.2')"
expect fail "a different Xcode is selected" \
  "$(pinned_root differ 27.2)" "$(fake_xcodebuild differ 'Xcode 27.3')"
expect fail "a patch release is not the pin" \
  "$(pinned_root patch 27.2)" "$(fake_xcodebuild patch 'Xcode 27.2.1')"
expect fail "xcodebuild prints something unexpected" \
  "$(pinned_root odd 27.2)" "$(fake_xcodebuild odd 'Command Line Tools only')"
expect fail "no .xcode-version" "${workdir}" "$(fake_xcodebuild none 'Xcode 27.2')"
expect fail "xcodebuild cannot run" "$(pinned_root broken 27.2)" "${workdir}/missing-xcodebuild"

finish_tests
