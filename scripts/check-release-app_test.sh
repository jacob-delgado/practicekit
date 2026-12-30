#!/usr/bin/env bash
#
# Tests for check-release-app.sh, on small apps built here with clang: a
# LAME.framework defining lame_init and calling Accelerate's
# vDSP_DFT_Execute, an executable calling it, and the license texts.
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
# The app's LAME computes its FFTs with Accelerate's vDSP_DFT_Execute.
readonly accelerate=(-framework Accelerate)
# A universal LAME: fht_SSE2 is SSE code, so only an x86_64 slice could
# hold it, and nm reads only the Mac's own slice unless asked.
readonly universal=(-arch arm64 -arch x86_64)
readonly lame_notice='LAME, copyright &copy; 1998&ndash;2017 the LAME project'
mkdir -p "${parts}"
printf 'int lame_init(void) { return 0; }\n' >"${parts}/lame.c"
printf '%s\n' 'void vDSP_DFT_Execute(const void *, const float *, const float *, float *, float *);' \
  'void fft_long(void) { vDSP_DFT_Execute(0, 0, 0, 0, 0); }' >"${parts}/fft.c"
printf 'void fht_SSE2(float *fz, int n) { (void)fz; (void)n; }\n' >"${parts}/fht.c"
printf '%s\n' '#ifdef __x86_64__' 'void fht_SSE2(float *fz, int n) { (void)fz; (void)n; }' '#endif' \
  >"${parts}/fht-x86.c"
printf '%s\n' 'void vDSP_DFT_Execute(const void *, const float *, const float *, float *, float *);' \
  '#ifndef __x86_64__' 'void fft_long(void) { vDSP_DFT_Execute(0, 0, 0, 0, 0); }' '#endif' \
  >"${parts}/fft-not-x86.c"
printf 'int lame_init(void);\nint main(void) { return lame_init(); }\n' >"${parts}/main.c"
xcrun clang -dynamiclib -install_name @rpath/LAME.framework/Versions/A/LAME \
  "${accelerate[@]}" -o "${parts}/LAME" "${parts}/lame.c" "${parts}/fft.c"
xcrun clang -dynamiclib -install_name @rpath/LAME.framework/Versions/A/LAME \
  "${accelerate[@]}" "${coverage[@]}" -o "${parts}/LAME-covered" "${parts}/lame.c" "${parts}/fft.c"
xcrun clang -dynamiclib -install_name @rpath/LAME.framework/Versions/A/LAME \
  -o "${parts}/LAME-own-fft" "${parts}/lame.c"
xcrun clang -dynamiclib -install_name @rpath/LAME.framework/Versions/A/LAME \
  "${accelerate[@]}" -o "${parts}/LAME-loading-only" "${parts}/lame.c"
xcrun clang -dynamiclib -install_name @rpath/LAME.framework/Versions/A/LAME \
  "${accelerate[@]}" -o "${parts}/LAME-fht" "${parts}/lame.c" "${parts}/fft.c" "${parts}/fht.c"
xcrun clang -dynamiclib -install_name @rpath/LAME.framework/Versions/A/LAME "${universal[@]}" \
  "${accelerate[@]}" -o "${parts}/LAME-universal" "${parts}/lame.c" "${parts}/fft.c"
xcrun clang -dynamiclib -install_name @rpath/LAME.framework/Versions/A/LAME "${universal[@]}" \
  "${accelerate[@]}" -o "${parts}/LAME-fht-x86" "${parts}/lame.c" "${parts}/fft.c" "${parts}/fht-x86.c"
xcrun clang -dynamiclib -install_name @rpath/LAME.framework/Versions/A/LAME "${universal[@]}" \
  "${accelerate[@]}" -o "${parts}/LAME-own-fft-x86" "${parts}/lame.c" "${parts}/fft-not-x86.c"
xcrun clang -o "${parts}/linked" "${parts}/main.c" "${parts}/LAME"
xcrun clang "${coverage[@]}" -o "${parts}/covered" "${parts}/main.c" "${parts}/LAME"
xcrun clang -o "${parts}/static" "${parts}/main.c" "${parts}/lame.c"
printf 'int other(void) { return 0; }\n' >"${parts}/other.c"
xcrun clang -dynamiclib -install_name @rpath/LAME.framework/Versions/A/LAME \
  -o "${parts}/not-LAME" "${parts}/other.c"
printf '#!/bin/sh\n' >"${parts}/text"
# Each mark of coverage alone: a coverage-mapping segment, a profile
# counters section, and the profile runtime's symbol.
printf '%s\n' '__attribute__((used, section("__LLVM_COV,__llvm_covfun")))' \
  'static const char mapping[] = "x";' >"${parts}/mapping.c"
printf '%s\n' '__attribute__((used, section("__DATA,__llvm_prf_cnts")))' \
  'static long counters[1];' >"${parts}/counters.c"
printf 'int __llvm_profile_runtime = 0;\n' >"${parts}/runtime.c"
for mark in mapping counters runtime; do
  xcrun clang -o "${parts}/${mark}" "${parts}/main.c" "${parts}/${mark}.c" "${parts}/LAME"
done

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
  printf '%s\n' "- LAME 3.100 (lame.example)" "  LAME.framework. In the app: Licenses/LAME/COPYING." \
    "- Kit 1.0" "  In the app: Licenses/Kit/LICENSE." "- Other Kit (a model)" \
    >"${bundle}/Contents/Resources/Licenses/NOTICE"
  echo "<p>${lame_notice}; Kit and Other Kit.</p>" >"${bundle}/Contents/Resources/Credits.html"
  echo "GNU Library General Public License" >"${bundle}/Contents/Resources/Licenses/LAME/COPYING"
  echo "GNU Lesser General Public License" >"${bundle}/Contents/Resources/Licenses/LAME/LGPL-2.1.txt"
  echo "MIT License" >"${bundle}/Contents/Resources/Licenses/Kit/LICENSE"
  echo "MIT License" >"${bundle}/Contents/Resources/Licenses/LICENSE"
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
missing_executable="$(app missing-executable linked LAME)"
plutil -replace CFBundleExecutable -string Missing "${missing_executable}/Contents/Info.plist"
not_lame="$(app not-lame linked not-LAME)"
own_fft="$(app own-fft linked LAME-own-fft)"
loading_only="$(app loading-only linked LAME-loading-only)"
fht="$(app fht linked LAME-fht)"
universal_lame="$(app universal linked LAME-universal)"
fht_x86="$(app fht-x86 linked LAME-fht-x86)"
own_fft_x86="$(app own-fft-x86 linked LAME-own-fft-x86)"
text_lame="$(app text-lame linked text)"
text_only="$(app text-only text LAME)"
rm -r "${text_only}/Contents/Frameworks"
second_lame="$(app second-lame linked LAME)"
mkdir -p "${second_lame}/Contents/Frameworks/Other.framework/Versions/A"
cp "${parts}/LAME" "${second_lame}/Contents/Frameworks/Other.framework/Versions/A/Other"
unlisted_framework="$(app unlisted-framework linked LAME)"
mkdir -p "${unlisted_framework}/Contents/Frameworks/Extra.framework/Versions/A"
cp "${parts}/not-LAME" "${unlisted_framework}/Contents/Frameworks/Extra.framework/Versions/A/Extra"
lgpl_unshipped="$(app lgpl-unshipped linked LAME)"
printf '%s\n' "- Thing 1.0" "  Thing.framework." "  SPDX-License-Identifier: LGPL-2.1-only" \
  >>"${lgpl_unshipped}/Contents/Resources/Licenses/NOTICE"
echo "<p>${lame_notice}; Kit, Other Kit and Thing.</p>" >"${lgpl_unshipped}/Contents/Resources/Credits.html"
# unlisted_bundle makes an app that also ships, at the path given under
# Contents, a bundle or library the NOTICE doesn't name, and prints it.
#   unlisted_bundle <name> <path>
unlisted_bundle() {
  local bundle
  bundle="$(app "$1" linked LAME)"
  mkdir -p "$(dirname "${bundle}/Contents/$2")"
  cp "${parts}/not-LAME" "${bundle}/Contents/$2"
  echo "${bundle}"
}
unlisted_dylib="$(unlisted_bundle unlisted-dylib Frameworks/libextra.dylib)"
unlisted_plugin="$(unlisted_bundle unlisted-plugin PlugIns/Extra.appex)"
unlisted_service="$(unlisted_bundle unlisted-service XPCServices/Helper.xpc)"
unlisted_login_item="$(unlisted_bundle unlisted-login-item Library/LoginItems/Login.app)"
star_bundle="$(unlisted_bundle star-bundle 'PlugIns/*')"
alternative_bundle="$(unlisted_bundle alternative-bundle 'PlugIns/x|LAME.framework')"
longer_name="$(app longer-name linked LAME)"
mkdir -p "${longer_name}/Contents/Frameworks/Extra.framework/Versions/A"
cp "${parts}/not-LAME" "${longer_name}/Contents/Frameworks/Extra.framework/Versions/A/Extra"
printf '%s\n' "  Beside BigExtra.framework." >>"${longer_name}/Contents/Resources/Licenses/NOTICE"
in_prose="$(app in-prose linked LAME)"
mkdir -p "${in_prose}/Contents/Frameworks/Extra.framework/Versions/A"
cp "${parts}/not-LAME" "${in_prose}/Contents/Frameworks/Extra.framework/Versions/A/Extra"
notice_file="${in_prose}/Contents/Resources/Licenses/NOTICE"
printf '%s\n' "The app holds Extra.framework too." "" "$(<"${notice_file}")" >"${notice_file}"
nested="$(app nested linked LAME)"
mkdir -p "${nested}/Contents/Resources/Helpers"
cp "${parts}/covered" "${nested}/Contents/Resources/Helpers/tool"
markdown="$(app markdown linked LAME)"
echo "# Notes" >"${markdown}/Contents/Resources/CLAUDE.md"
nested_markdown="$(app nested-markdown linked LAME)"
echo "# Read me" >"${nested_markdown}/Contents/Resources/Licenses/Kit/README.md"
for mark in mapping counters runtime; do
  app "${mark}" "${mark}" LAME >/dev/null
done
no_own_license="$(app no-own-license linked LAME)"
rm "${no_own_license}/Contents/Resources/Licenses/LICENSE"
no_lgpl_2_1="$(app no-lgpl-2-1 linked LAME)"
rm "${no_lgpl_2_1}/Contents/Resources/Licenses/LAME/LGPL-2.1.txt"
unnamed_lame="$(app unnamed-lame linked LAME)"
rm "${unnamed_lame}/Contents/Resources/Licenses/LAME/COPYING"
printf '%s\n' "- LAME 3.100 (lame.example)" "- Kit 1.0" "  In the app: Licenses/Kit/LICENSE." \
  >"${unnamed_lame}/Contents/Resources/Licenses/NOTICE"
nothing_named="$(app nothing-named linked LAME)"
echo "No licenses here." >"${nothing_named}/Contents/Resources/Licenses/NOTICE"

no_credits="$(app no-credits linked LAME)"
rm "${no_credits}/Contents/Resources/Credits.html"
short_credits="$(app short-credits linked LAME)"
echo "<p>${lame_notice}; Kit.</p>" >"${short_credits}/Contents/Resources/Credits.html"
no_lame_notice="$(app no-lame-notice linked LAME)"
echo "<p>These licenses, LAME&rsquo;s included, are inside the app. Kit and Other Kit.</p>" \
  >"${no_lame_notice}/Contents/Resources/Credits.html"
wrapped_credits="$(app wrapped-credits linked LAME)"
printf '<p>%s; Kit and Other\n  Kit.</p>\n' "${lame_notice}" \
  >"${wrapped_credits}/Contents/Resources/Credits.html"
forged_notice="$(app forged-notice linked LAME)"
printf '  Supplier: Other\037People\n' >>"${forged_notice}/Contents/Resources/Licenses/NOTICE"
nothing_listed="$(app nothing-listed linked LAME)"
printf '%s\n' "LAME: Licenses/LAME/COPYING" "Kit: Licenses/Kit/LICENSE" \
  >"${nothing_listed}/Contents/Resources/Licenses/NOTICE"

# app_listing makes an app whose NOTICE goes on with the lines given, after
# its five, and whose credits name Third Kit too, but never Lost Kit.
#   app_listing <name> <line>...
app_listing() {
  local bundle
  bundle="$(app "$1" linked LAME)"
  shift
  printf '%s\n' "$@" >>"${bundle}/Contents/Resources/Licenses/NOTICE"
  echo "<p>${lame_notice}; Kit, Other Kit and Third Kit.</p>" >"${bundle}/Contents/Resources/Credits.html"
}
app_listing three-names "- Kit 1.0, Lost Kit 2.0 and Third Kit 3.0"
app_listing wrapped-pair "- Third Kit 3.0 and" "  Lost Kit 4.0"
app_listing tab-bullet "$(printf -- '-\tLost Kit 1.0')"
app_listing star-bullet "* Lost Kit 1.0"
app_listing indented-bullet "  - Lost Kit 1.0"
app_listing plus-bullet "+ Lost Kit 1.0"
app_listing joined-names "- Third Kit and Lost Kit 1.0"
app_listing glued-version "- Third Kit 3.0/Lost-Kit"
app_listing note-with-version "- Third Kit 3.0 (with Lost Kit 2.0)"
app_listing note-with-and "- Third Kit (Lost Kit and Kit)"
app_listing note-with-comma "- Third Kit 3.0 (Lost Kit, Kit)"

mkdir -p "${workdir}/same/checkouts/Kit" "${workdir}/changed/checkouts/Kit"
echo "MIT License" >"${workdir}/same/checkouts/Kit/LICENSE"
echo "Apache License" >"${workdir}/changed/checkouts/Kit/LICENSE"
mkdir -p "${workdir}/unlicensed/checkouts/Kit" "${workdir}/elsewhere/checkouts/Elsewhere" \
  "${workdir}/renamed/checkouts/Kit" "${workdir}/renamed/checkouts/kit-extras"
echo "MIT License" >"${workdir}/renamed/checkouts/Kit/LICENSE"
echo "MIT License" >"${workdir}/renamed/checkouts/kit-extras/LICENSE"
echo "MIT License" >"${workdir}/unlicensed/checkouts/Kit/LICENSE.md"
echo "MIT License" >"${workdir}/elsewhere/checkouts/Elsewhere/LICENSE"

mkdir -p "${workdir}/downloaded/checkouts/Kit" "${workdir}/downloaded/artifacts/kit/Closed/Closed.xcframework" \
  "${workdir}/downloaded-named/checkouts/Kit" "${workdir}/downloaded-named/artifacts/kit/LAME/LAME.xcframework" \
  "${workdir}/downloaded-named/artifacts/extract/kit/Closed"
echo "MIT License" >"${workdir}/downloaded/checkouts/Kit/LICENSE"
echo "MIT License" >"${workdir}/downloaded-named/checkouts/Kit/LICENSE"

expect_exit 2 "no app given" "${script}"
expect_output fail "a Markdown file in the app" \
  "Contents/Resources/CLAUDE.md is Markdown, which the app mustn't bundle" \
  "${script}" "${markdown}"
expect_output fail "a Markdown file deep in the app" \
  "Contents/Resources/Licenses/Kit/README.md is Markdown" "${script}" "${nested_markdown}"
expect_exit 2 "an app that isn't there" "${script}" "${workdir}/none/Test.app"
expect_output 2 "an app whose Info.plist names no executable" "names no executable" \
  "${script}" "${no_executable}"
expect_output 2 "an app without the executable its Info.plist names" \
  "has no executable at Contents/MacOS/Missing" "${script}" "${missing_executable}"
expect_output 2 "a source-packages folder without checkouts" "holds no package checkouts" \
  "${script}" "${shipped}" "${workdir}"
expect_output pass "an app that ships as its NOTICE says" "ships LAME as its own library" \
  "${script}" "${shipped}"
expect_output pass "an app with a universal LAME, every slice on Accelerate" \
  "ships LAME as its own library" "${script}" "${universal_lame}"
expect_output fail "LAME linked into the executable" "Contents/MacOS/Test defines LAME's functions" \
  "${script}" "${static}"
expect_output fail "no LAME.framework" "no LAME.framework in Contents/Frameworks" \
  "${script}" "${static}"
expect_output fail "an executable that doesn't load LAME" \
  "Contents/MacOS/Test doesn't load @rpath/LAME.framework/Versions/A/LAME" \
  "${script}" "${static}"
expect_output fail "a LAME.framework that isn't LAME" "LAME.framework doesn't define lame_init" \
  "${script}" "${not_lame}"
expect_output fail "a LAME.framework that isn't a binary" "LAME.framework doesn't define lame_init" \
  "${script}" "${text_lame}"
expect_output fail "a LAME.framework that doesn't load Accelerate, as with fft.c back" \
  "LAME.framework doesn't compute its FFTs with Accelerate's vDSP_DFT_Execute" \
  "${script}" "${own_fft}"
expect_output fail "a LAME.framework that loads Accelerate but computes no FFT there" \
  "LAME.framework doesn't compute its FFTs with Accelerate's vDSP_DFT_Execute" \
  "${script}" "${loading_only}"
expect_output fail "a LAME.framework with fht_SSE2, fft.c's transform in SSE" \
  "LAME.framework defines fht_SSE2" "${script}" "${fht}"
expect_output fail "a universal LAME.framework whose x86_64 code alone has fht_SSE2" \
  "LAME.framework defines fht_SSE2 for x86_64" "${script}" "${fht_x86}"
expect_output fail "a universal LAME.framework whose x86_64 code alone has its own FFTs" \
  "LAME.framework doesn't compute its FFTs with Accelerate's vDSP_DFT_Execute for x86_64" \
  "${script}" "${own_fft_x86}"
expect_output fail "an app with no binary" "no binary found in ${text_only}" "${script}" "${text_only}"
expect_output fail "a framework the NOTICE doesn't name" \
  "Contents/Frameworks/Extra.framework ships in the app, but no NOTICE component names Extra.framework" \
  "${script}" "${unlisted_framework}"
expect_output fail "a library in Contents/Frameworks the NOTICE doesn't name" \
  "Contents/Frameworks/libextra.dylib ships in the app, but no NOTICE component names libextra.dylib" \
  "${script}" "${unlisted_dylib}"
expect_output fail "a plug-in the NOTICE doesn't name" \
  "Contents/PlugIns/Extra.appex ships in the app, but no NOTICE component names Extra.appex" \
  "${script}" "${unlisted_plugin}"
expect_output fail "an XPC service the NOTICE doesn't name" \
  "Contents/XPCServices/Helper.xpc ships in the app, but no NOTICE component names Helper.xpc" \
  "${script}" "${unlisted_service}"
expect_output fail "a login item the NOTICE doesn't name" \
  "Contents/Library/LoginItems/Login.app ships in the app, but no NOTICE component names Login.app" \
  "${script}" "${unlisted_login_item}"
expect_output fail "a plug-in named *, which as a pattern matches any text" \
  "Contents/PlugIns/* ships in the app, but no NOTICE component names *" "${script}" "${star_bundle}"
expect_output fail "a plug-in named x|LAME.framework, which as a pattern matches LAME's" \
  "Contents/PlugIns/x|LAME.framework ships in the app, but no NOTICE component names x|LAME.framework" \
  "${script}" "${alternative_bundle}"
expect_output fail "a framework the NOTICE names only inside a longer name" \
  "no NOTICE component names Extra.framework" "${script}" "${longer_name}"
expect_output fail "a framework the NOTICE names only in its prose" \
  "no NOTICE component names Extra.framework" "${script}" "${in_prose}"
expect_output fail "a component under the LGPL whose framework the app doesn't ship" \
  "Thing is under the LGPL, so it ships as Thing.framework in Contents/Frameworks, which the app doesn't hold" \
  "${script}" "${lgpl_unshipped}"
expect_output fail "LAME's functions in a second framework" \
  "Contents/Frameworks/Other.framework/Versions/A/Other defines LAME's functions" \
  "${script}" "${second_lame}"
expect_output fail "a covered binary deep in the app" \
  "Contents/Resources/Helpers/tool carries code-coverage instrumentation" "${script}" "${nested}"
for mark in mapping counters runtime; do
  expect_output fail "an executable with coverage's ${mark} alone" \
    "Contents/MacOS/Test carries code-coverage instrumentation" "${script}" "${workdir}/${mark}/Test.app"
done
expect_output fail "a covered executable" "Contents/MacOS/Test carries code-coverage instrumentation" \
  "${script}" "${covered}"
expect_output fail "a covered framework" \
  "Contents/Frameworks/LAME.framework/Versions/A/LAME carries code-coverage instrumentation" \
  "${script}" "${covered_lame}"
expect_output fail "no NOTICE" "no NOTICE in Contents/Resources/Licenses" "${script}" "${no_notice}"
expect_output fail "a license NOTICE names, missing" \
  "NOTICE names Licenses/LAME/COPYING, which Contents/Resources doesn't hold" \
  "${script}" "${no_license}"
expect_output fail "no license of PracticeKit's own" "no Licenses/LICENSE in Contents/Resources" \
  "${script}" "${no_own_license}"
expect_output fail "no LAME license, and a NOTICE that doesn't name it" \
  "no Licenses/LAME/COPYING in Contents/Resources" "${script}" "${unnamed_lame}"
expect_output fail "no LGPL 2.1 text, for LAME's part under it" \
  "no Licenses/LAME/LGPL-2.1.txt in Contents/Resources" "${script}" "${no_lgpl_2_1}"
expect_output fail "a NOTICE naming no license" "the NOTICE names no license text" \
  "${script}" "${nothing_named}"
expect_output fail "a NOTICE whose components can't be read, so nothing is held to it" \
  "the NOTICE in Contents/Resources/Licenses holds text but no component notice_components can read" \
  "${script}" "${nothing_named}"
expect_output fail "a NOTICE line holding a control character, which could forge a field" \
  "holds a control character, which could forge a component's fields" \
  "${script}" "${forged_notice}"
expect_output fail "no Credits.html" "no Credits.html in Contents/Resources" "${script}" "${no_credits}"
expect_output fail "credits that leave out a component NOTICE lists" \
  "the About window's credits (Credits.html) don't name Other Kit, which the NOTICE lists" \
  "${script}" "${short_credits}"
expect_output fail "credits that mention LAME but give no copyright for it" \
  "the About window's credits give no copyright notice for LAME" "${script}" "${no_lame_notice}"
expect_exit pass "credits that wrap a name onto the next line" "${script}" "${wrapped_credits}"
expect_output fail "a NOTICE listing no component" "the NOTICE lists no component" \
  "${script}" "${nothing_listed}"
for listing in three-names wrapped-pair tab-bullet star-bullet indented-bullet plus-bullet \
  joined-names glued-version note-with-version note-with-and note-with-comma; do
  expect_output fail "a NOTICE line, ${listing}, that isn't one component" \
    "NOTICE's line 6 can't be read as one component" "${script}" "${workdir}/${listing}/Test.app"
done
expect_exit pass "a license the same as its package's" "${script}" "${shipped}" "${workdir}/same"
expect_output fail "a license other than its package's" \
  "Licenses/Kit/LICENSE isn't the Kit package's LICENSE as built" \
  "${script}" "${shipped}" "${workdir}/changed"

expect_output fail "a package checkout without the license NOTICE names" \
  "the Kit package's checkout holds no LICENSE to compare Licenses/Kit/LICENSE with" \
  "${script}" "${shipped}" "${workdir}/unlicensed"
expect_output fail "a package checkout whose license the NOTICE doesn't name, beside one it does" \
  "the build checked out kit-extras, but the NOTICE names no license of it in Licenses/kit-extras/" \
  "${script}" "${shipped}" "${workdir}/renamed"
expect_output fail "a binary target the build downloaded that the NOTICE doesn't name" \
  "the build downloaded the binary target Closed (artifacts/kit/Closed), but no NOTICE component names Closed.xcframework or Closed.framework" \
  "${script}" "${shipped}" "${workdir}/downloaded"
expect_exit pass "a binary target the NOTICE names, and SwiftPM's own extract folder" \
  "${script}" "${shipped}" "${workdir}/downloaded-named"
expect_output fail "source packages that hold none of the licenses" \
  "so none was compared with its package's" "${script}" "${shipped}" "${workdir}/elsewhere"

finish_tests
