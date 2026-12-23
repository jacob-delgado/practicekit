#!/usr/bin/env bash
#
# Tests for check-app-settles.sh, with stand-in apps that idle or spin and a
# stand-in xcodebuild that names the released app's bundle identifier.
#
# Usage:
#   scripts/check-app-settles_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly check="${here}/check-app-settles.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

readonly released="io.example.practice"

# The stand-in xcodebuild: the released configuration's build settings.
xcodebuild="${workdir}/xcodebuild"
printf '#!/usr/bin/env bash\nprintf "    PRODUCT_NAME = Practice\\n    PRODUCT_BUNDLE_IDENTIFIER = %s\\n"\n' \
  "${released}" >"${xcodebuild}"
chmod +x "${xcodebuild}"

# stand_in writes an app bundle whose executable runs the script, under the
# bundle identifier, and prints the executable's path.
#   stand_in <name> <bundle-identifier> <script>
stand_in() {
  local contents="${workdir}/$1.app/Contents"
  mkdir -p "${contents}/MacOS"
  plutil -create xml1 "${contents}/Info.plist"
  plutil -insert CFBundleIdentifier -string "$2" "${contents}/Info.plist"
  printf '#!/usr/bin/env bash\n%s\n' "$3" >"${contents}/MacOS/$1"
  chmod +x "${contents}/MacOS/$1"
  printf '%s\n' "${contents}/MacOS/$1"
}

readonly debug="${released}.debug"
idle="$(stand_in idle "${debug}" 'sleep 30')"
spin="$(stand_in spin "${debug}" 'while :; do :; done')"
# A slow machine's app: busy for its first seconds, then at rest.
# shellcheck disable=SC2016 # expanded by the stand-in as it runs
slow="$(stand_in slow "${debug}" 'end=$((SECONDS + 3))
while ((SECONDS < end)); do :; done
sleep 30')"
quits="$(stand_in quits "${debug}" 'exit 0')"
released_app="$(stand_in released "${released}" 'sleep 30')"
bare="${workdir}/bare"
printf '#!/usr/bin/env bash\nsleep 30\n' >"${bare}"
chmod +x "${bare}"

# settles runs the gate with the stand-in xcodebuild.
#   settles <command-args>...
settles() {
  XCODEBUILD="${xcodebuild}" "${check}" "$@"
}

expect_exit pass "an app at rest" settles "${idle}" 1
# The hooks pass a path relative to the repository, as just's recipe does.
expect_exit pass "an app named by a relative path" \
  run_in "${workdir}" settles idle.app/Contents/MacOS/idle 1
# At a 1% ceiling: on a loaded runner a busy loop shares the CPU, and
# once read at 27%, under the default 30%, which passed it.
expect_output fail "an app that keeps working" "is still busy after launch" \
  settles "${spin}" 1 1 6
expect_exit pass "an app slow to settle" settles "${slow}" 1
expect_output fail "an app that quits at launch" "quit or crashed within 1s of launch" \
  settles "${quits}" 1
expect_output fail "no app" "check-app-settles.sh <app-executable>" \
  settles "${workdir}/missing"
expect_output fail "an app with the released app's identifier" \
  "has the released app's bundle identifier (${released})" settles "${released_app}" 1
expect_output fail "an executable outside an app" "no Info.plist" settles "${bare}" 1
expect_output fail "xcodebuild cannot run" "could not read the released app's" \
  env XCODEBUILD="${workdir}/missing-xcodebuild" "${check}" "${idle}" 1

finish_tests
