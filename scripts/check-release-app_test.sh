#!/usr/bin/env bash
#
# Tests for check-release-app.sh, on small apps built here with clang: a
# LAME.framework defining lame_init, an executable calling it, and the
# license texts.
#
# Usage:
#   scripts/check-release-app_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/check-release-app.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

readonly parts="${workdir}/parts"
readonly coverage=(-fprofile-instr-generate -fcoverage-mapping)
mkdir -p "${parts}"
printf 'int lame_init(void) { return 0; }\n' >"${parts}/lame.c"
printf 'int lame_init(void);\nint main(void) { return lame_init(); }\n' >"${parts}/main.c"
xcrun clang -dynamiclib -install_name @rpath/LAME.framework/Versions/A/LAME \
  -o "${parts}/LAME" "${parts}/lame.c"
xcrun clang -dynamiclib -install_name @rpath/LAME.framework/Versions/A/LAME \
  "${coverage[@]}" -o "${parts}/LAME-covered" "${parts}/lame.c"
xcrun clang -o "${parts}/linked" "${parts}/main.c" "${parts}/LAME"
xcrun clang "${coverage[@]}" -o "${parts}/covered" "${parts}/main.c" "${parts}/LAME"
xcrun clang -o "${parts}/static" "${parts}/main.c" "${parts}/lame.c"

# app makes an app with the executable and the LAME library given, and the
# license texts its NOTICE names, and prints its path.
#   app <name> <executable> <lame-library>
app() {
  local bundle="${workdir}/$1/Test.app"
  mkdir -p "${bundle}/Contents/MacOS" "${bundle}/Contents/Frameworks/LAME.framework/Versions/A" \
    "${bundle}/Contents/Resources/Licenses/LAME" "${bundle}/Contents/Resources/Licenses/Kit"
  plutil -create xml1 "${bundle}/Contents/Info.plist"
  plutil -insert CFBundleExecutable -string Test "${bundle}/Contents/Info.plist"
  cp "${parts}/$2" "${bundle}/Contents/MacOS/Test"
  cp "${parts}/$3" "${bundle}/Contents/Frameworks/LAME.framework/Versions/A/LAME"
  printf '%s\n' "- LAME 3.100 (lame.example)" "  In the app: Licenses/LAME/COPYING." \
    "- Kit 1.0 and Other Kit 2.0" "  In the app: Licenses/Kit/LICENSE." \
    >"${bundle}/Contents/Resources/Licenses/NOTICE"
  echo "<p>LAME, Kit and Other Kit.</p>" >"${bundle}/Contents/Resources/Credits.html"
  echo "GNU Library General Public License" >"${bundle}/Contents/Resources/Licenses/LAME/COPYING"
  echo "MIT License" >"${bundle}/Contents/Resources/Licenses/Kit/LICENSE"
  echo "${bundle}"
}

shipped="$(app shipped linked LAME)"
static="$(app static static LAME)"
rm -r "${static}/Contents/Frameworks/LAME.framework"
covered="$(app covered covered LAME)"
covered_lame="$(app covered-lame linked LAME-covered)"
no_notice="$(app no-notice linked LAME)"
rm "${no_notice}/Contents/Resources/Licenses/NOTICE"
no_license="$(app no-license linked LAME)"
rm "${no_license}/Contents/Resources/Licenses/LAME/COPYING"
no_executable="$(app no-executable linked LAME)"
plutil -remove CFBundleExecutable "${no_executable}/Contents/Info.plist"
nothing_named="$(app nothing-named linked LAME)"
echo "No licenses here." >"${nothing_named}/Contents/Resources/Licenses/NOTICE"

no_credits="$(app no-credits linked LAME)"
rm "${no_credits}/Contents/Resources/Credits.html"
short_credits="$(app short-credits linked LAME)"
echo "<p>LAME and Kit.</p>" >"${short_credits}/Contents/Resources/Credits.html"
nothing_listed="$(app nothing-listed linked LAME)"
printf '%s\n' "LAME: Licenses/LAME/COPYING" "Kit: Licenses/Kit/LICENSE" \
  >"${nothing_listed}/Contents/Resources/Licenses/NOTICE"

mkdir -p "${workdir}/same/checkouts/Kit" "${workdir}/changed/checkouts/Kit"
echo "MIT License" >"${workdir}/same/checkouts/Kit/LICENSE"
echo "Apache License" >"${workdir}/changed/checkouts/Kit/LICENSE"

expect_exit 2 "no app given" "${script}"
expect_exit 2 "an app that isn't there" "${script}" "${workdir}/none/Test.app"
expect_output 2 "an app whose Info.plist names no executable" "names no executable" \
  "${script}" "${no_executable}"
expect_output 2 "a source-packages folder without checkouts" "holds no package checkouts" \
  "${script}" "${shipped}" "${workdir}"
expect_output pass "an app that ships as its NOTICE says" "ships LAME as its own library" \
  "${script}" "${shipped}"
expect_output fail "LAME linked into the executable" "Contents/MacOS/Test defines LAME's functions" \
  "${script}" "${static}"
expect_output fail "no LAME.framework" "no LAME.framework in Contents/Frameworks" \
  "${script}" "${static}"
expect_output fail "an executable that doesn't load LAME" \
  "Contents/MacOS/Test doesn't load @rpath/LAME.framework/Versions/A/LAME" \
  "${script}" "${static}"
expect_output fail "a covered executable" "Contents/MacOS/Test carries code-coverage instrumentation" \
  "${script}" "${covered}"
expect_output fail "a covered framework" \
  "Contents/Frameworks/LAME.framework/Versions/A/LAME carries code-coverage instrumentation" \
  "${script}" "${covered_lame}"
expect_output fail "no NOTICE" "no NOTICE in Contents/Resources/Licenses" "${script}" "${no_notice}"
expect_output fail "a license NOTICE names, missing" \
  "NOTICE names Licenses/LAME/COPYING, which Contents/Resources doesn't hold" \
  "${script}" "${no_license}"
expect_output fail "a NOTICE naming no license" "the NOTICE names no license text" \
  "${script}" "${nothing_named}"
expect_output fail "no Credits.html" "no Credits.html in Contents/Resources" "${script}" "${no_credits}"
expect_output fail "credits that leave out a component NOTICE lists" \
  "the About window's credits (Credits.html) don't name Other Kit, which the NOTICE lists" \
  "${script}" "${short_credits}"
expect_output fail "a NOTICE listing no component" "the NOTICE lists no component" \
  "${script}" "${nothing_listed}"
expect_exit pass "a license the same as its package's" "${script}" "${shipped}" "${workdir}/same"
expect_output fail "a license other than its package's" \
  "Licenses/Kit/LICENSE isn't the Kit package's LICENSE as built" \
  "${script}" "${shipped}" "${workdir}/changed"

finish_tests
