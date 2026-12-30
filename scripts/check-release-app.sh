#!/usr/bin/env bash
#
# Fail unless a built app ships as its NOTICE says.
#
# Usage:
#   scripts/check-release-app.sh <app> [source-packages]
#
# Reads the app `just build-release` builds, as a release builds it, and fails
# unless:
# - LAME, under the LGPL, is a library of its own: Contents/Frameworks holds
#   LAME.framework, the app's executable loads it by its install name, and no
#   other binary in the app defines LAME's functions (`_lame_*`, `_id3tag_*`),
#   as a static link or mergeable libraries would;
# - LAME.framework computes its FFTs with Accelerate, calling
#   vDSP_DFT_Execute, in place of LAME's fft.c, which may fall under the
#   GPL, and doesn't define fht_SSE2, fft.c's transform in SSE, in any of
#   its slices: an update of LAME that brought either back in place of
#   AccelerateFFT would show;
# - no binary in the app carries code-coverage instrumentation (an
#   __LLVM_COV segment, an __llvm_prf_* section or the profile runtime),
#   which counts every call the app makes and may write a profile when it
#   quits;
# - Contents/Resources/Licenses holds the NOTICE, PracticeKit's own LICENSE,
#   LAME's COPYING and the LGPL 2.1 one of its files is under, and every
#   license text the NOTICE names there (Licenses/<component>/<file>);
# - the About window's credits (Contents/Resources/Credits.html) name every
#   component the NOTICE lists, one to a bulleted line, "- <name> <version>",
#   "- <name> (<note>)" or both, and the NOTICE has no bulleted line of another
#   shape; and they give LAME's copyright notice;
# - whatever the app embeds in Contents/Frameworks, Contents/PlugIns,
#   Contents/XPCServices and Contents/Library/LoginItems (Foo.framework,
#   libfoo.dylib) is named, a whole word, in a NOTICE component's lines,
#   so none ships without its component; and every component under the
#   LGPL ships as a framework named for it;
# - the app holds no Markdown (*.md) file.
# Given source-packages, the folder of the build's package checkouts
# (DerivedData's SourcePackages), a license text copied from a package must
# also match that package's own, so a version whose license changed can't
# ship with the old one; at least one must have been compared; and every
# package the build checked out must have had its license compared: the
# NOTICE names one in Licenses/<checkout>/; and every binary target it
# downloaded (artifacts/<package>/<target>) must be named by a NOTICE
# component, as <target>.xcframework or <target>.framework. Each ships in
# the app today;
# a package the build uses but the app doesn't ship would need its own
# exception here, with its reason. check-notice.sh holds the NOTICE to the
# repository's pins, vendored code and models.
set -euo pipefail

usage() {
  sed -n '5,6p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

if (($# < 1 || $# > 2)) || [[ ! -d "$1" ]]; then
  usage
  exit 2
fi
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/notice.sh
source "${here}/lib/notice.sh"

readonly app="${1%/}" packages="${2:-}"
if [[ -n "${packages}" && ! -d "${packages}/checkouts" ]]; then
  echo "check-release-app: ${packages} holds no package checkouts" >&2
  exit 2
fi
if ! name="$(plutil -extract CFBundleExecutable raw -o - "${app}/Contents/Info.plist" 2>/dev/null)"; then
  echo "check-release-app: ${app}'s Info.plist names no executable" >&2
  exit 2
fi
readonly name executable="${app}/Contents/MacOS/${name}"
if [[ ! -f "${executable}" ]]; then
  echo "check-release-app: ${app} has no executable at Contents/MacOS/${name}" >&2
  exit 2
fi
readonly lame="${app}/Contents/Frameworks/LAME.framework/Versions/A/LAME"
readonly lame_install_name="@rpath/LAME.framework/Versions/A/LAME"
readonly resources="${app}/Contents/Resources"
# LAME's copyright notice as the credits give it: a year span, then its
# holders, the LAME project among them. LGPL section 6 asks for it.
readonly lame_notice='(&copy;|©) ?[0-9]{4}(&ndash;|–|-)[0-9]{4}[^<]* the LAME project'

problems=0
compared=0

# refuse prints why the app fails, and counts it.
#   refuse <reason>
refuse() {
  echo "check-release-app: $1" >&2
  problems=$((problems + 1))
}

# The checks that compare what the app ships with the NOTICE's
# components pass on none, so a NOTICE whose components can't be read is
# refused here, once.
components=""
if [[ -s "${resources}/Licenses/NOTICE" ]]; then
  components="$(notice_components "${resources}/Licenses/NOTICE")"
  if [[ -z "${components}" ]]; then
    refuse "the NOTICE in Contents/Resources/Licenses holds text but no component notice_components can read ('- <name> <version>'), so the frameworks, binary targets and package checkouts the app ships were compared with nothing"
  fi
fi
readonly components

# check_lame_is_its_own_library refuses an app whose LAME isn't the
# framework its executable loads.
# Each tool's output is read whole before grep, which quits at its first
# match: piped, the tool could die of SIGPIPE, failing the pipeline.
check_lame_is_its_own_library() {
  local symbols libraries
  if [[ ! -f "${lame}" ]]; then
    refuse "no LAME.framework in Contents/Frameworks: LAME must ship as a library of its own (NOTICE)"
  else
    symbols="$(xcrun nm -U -j "${lame}")" || symbols=""
    if ! grep -q -x '_lame_init' <<<"${symbols}"; then
      refuse "LAME.framework doesn't define lame_init, so it isn't LAME"
    fi
  fi
  libraries="$(xcrun otool -L "${executable}")"
  if ! grep -q -F "	${lame_install_name} (" <<<"${libraries}"; then
    refuse "Contents/MacOS/${name} doesn't load ${lame_install_name}"
  fi
}

# check_lame_ffts refuses a LAME.framework whose FFTs may be fft.c's: one
# with a slice that doesn't call vDSP_DFT_Execute, as AccelerateFFT does,
# or that defines fht_SSE2. Each slice is read in turn, as nm alone reads
# only the Mac's own, and fht_SSE2, SSE code, could only be in an x86_64
# one. A symbol imported or exported survives stripping, as fft.c's own
# fht, a static function, wouldn't; but were LAME to export only lame.h's
# functions (an exports list, hidden visibility), fht_SSE2 would be local
# and stripped, and the second check would see nothing. Loading Accelerate
# alone would say nothing of who uses it. A LAME lipo can't read was
# refused above, as not LAME.
check_lame_ffts() {
  local listed architectures architecture imports exports
  [[ -f "${lame}" ]] || return 0
  listed="$(xcrun lipo -archs "${lame}" 2>/dev/null)" || return 0
  read -r -a architectures <<<"${listed}"
  for architecture in "${architectures[@]}"; do
    imports="$(xcrun nm -arch "${architecture}" -u -j "${lame}")"
    exports="$(xcrun nm -arch "${architecture}" -U -j "${lame}")"
    if ! grep -q -x '_vDSP_DFT_Execute' <<<"${imports}"; then
      refuse "LAME.framework doesn't compute its FFTs with Accelerate's vDSP_DFT_Execute for ${architecture}, so they may be LAME's fft.c, which may fall under the GPL and mustn't ship (NOTICE)"
    fi
    if grep -q -x '_fht_SSE2' <<<"${exports}"; then
      refuse "LAME.framework defines fht_SSE2 for ${architecture}, fft.c's transform in SSE, which may fall under the GPL and mustn't ship (NOTICE)"
    fi
  done
}

# check_binary refuses a binary with coverage instrumentation, or with
# LAME's code in it when it isn't LAME's own.
#   check_binary <file>
check_binary() {
  local file="$1" relative="${1#"${app}"/}" load_commands symbols
  load_commands="$(xcrun otool -l "${file}")"
  symbols="$(xcrun nm -U -j "${file}")"
  if grep -q -E 'segname __LLVM_COV|sectname __llvm_prf_' <<<"${load_commands}" \
    || grep -q -x '___llvm_profile_runtime' <<<"${symbols}"; then
    refuse "${relative} carries code-coverage instrumentation (__LLVM_COV, __llvm_prf_*, the profile runtime)"
  fi
  [[ "${file}" != "${lame}" ]] || return 0
  if grep -q -E '^_(lame|id3tag)_' <<<"${symbols}"; then
    refuse "${relative} defines LAME's functions: LAME's code belongs only in LAME.framework (NOTICE)"
  fi
}

# check_binaries runs check_binary on every Mach-O file in the app: a build's
# product, which git doesn't track, so found with find.
check_binaries() {
  local file checked=0
  while IFS= read -r -d '' file; do
    [[ "$(file -b "${file}")" == Mach-O* ]] || continue
    check_binary "${file}"
    checked=$((checked + 1))
  done < <(find "${app}" -type f -print0)
  if ((checked == 0)); then
    refuse "no binary found in ${app}, so none was checked"
  fi
}

# check_license refuses a license text NOTICE names that the app lacks, or
# that differs from the package's own it was copied from: the checkout
# named for its component, where there is one.
#   check_license <Licenses/component/file>
check_license() {
  local path="$1" component file original
  if [[ ! -s "${resources}/${path}" ]]; then
    refuse "NOTICE names ${path}, which Contents/Resources doesn't hold"
    return 0
  fi
  [[ -n "${packages}" ]] || return 0
  component="${path#Licenses/}"
  component="${component%%/*}"
  file="${path##*/}"
  [[ -d "${packages}/checkouts/${component}" ]] || return 0
  original="${packages}/checkouts/${component}/${file}"
  if [[ ! -f "${original}" ]]; then
    refuse "the ${component} package's checkout holds no ${file} to compare ${path} with"
    return 0
  fi
  compared=$((compared + 1))
  if ! cmp -s "${original}" "${resources}/${path}"; then
    refuse "${path} isn't the ${component} package's ${file} as built (${original}): copy that over the repository's copy"
  fi
}

# require_license refuses an app without a license text that must go with
# it, whether or not the NOTICE names it.
#   require_license <Licenses/path> <reason>
require_license() {
  if [[ ! -s "${resources}/$1" ]]; then
    refuse "no $1 in Contents/Resources: $2"
  fi
}

# check_licenses refuses an app without its NOTICE, its own license or
# LAME's, or a license text the NOTICE names.
check_licenses() {
  local notice="${resources}/Licenses/NOTICE" path named=0
  require_license Licenses/LICENSE "the MIT License asks that PracticeKit's go with every copy"
  require_license Licenses/LAME/COPYING "LAME's LGPL asks that it go with every copy"
  require_license Licenses/LAME/LGPL-2.1.txt "LAME's gain_analysis.c is under the LGPL 2.1, which asks that it go with every copy"
  if [[ ! -s "${notice}" ]]; then
    refuse "no NOTICE in Contents/Resources/Licenses"
    return 0
  fi
  while IFS= read -r path; do
    check_license "${path}"
    named=$((named + 1))
  done < <(notice_license_paths <"${notice}" | sort -u)
  if ((named == 0)); then
    refuse "the NOTICE names no license text in Licenses/, so none was checked"
  elif [[ -n "${packages}" ]] && ((compared == 0)); then
    refuse "no license the NOTICE names has a package checkout in ${packages}, so none was compared with its package's"
  fi
}

# check_frameworks refuses code the app embeds beside its own that no
# NOTICE component names, a whole word in its lines: whatever sits in
# Contents/Frameworks (a framework or a library), Contents/PlugIns,
# Contents/XPCServices or Contents/Library/LoginItems.
check_frameworks() {
  local place embedded bundle
  [[ -n "${components}" ]] || return 0
  for place in Frameworks PlugIns XPCServices Library/LoginItems; do
    [[ -d "${app}/Contents/${place}" ]] || continue
    while IFS= read -r -d '' embedded; do
      bundle="${embedded##*/}"
      # shellcheck disable=SC2310 # named only returns a status
      if ! named "${bundle}"; then
        refuse "Contents/${place}/${bundle} ships in the app, but no NOTICE component names ${bundle}: list its component, with its license"
      fi
    done < <(find "${app}/Contents/${place}" -mindepth 1 -maxdepth 1 -print0)
  done
}

# named passes when a NOTICE component's lines name the word given whole,
# not as part of a longer name (Foo.framework isn't BigFoo.framework's).
# The word is a file's name, so it is matched as written, never as a
# pattern (a plug-in named * would match anything), and handed to awk
# through its environment, which leaves backslashes as they are.
#   named <word>
named() {
  NAMED_WORD="$1" awk -F"${notice_separator}" '
    function whole(text, word,    from, at, before, after) {
      for (from = 1; (at = index(substr(text, from), word)) > 0; from += at) {
        before = substr(text, from + at - 2, 1)
        after = substr(text, from + at - 1 + length(word), 1)
        if ((from + at == 2 || before !~ /[A-Za-z0-9_.-]/) && after !~ /[A-Za-z0-9_-]/) return 1
      }
      return 0
    }
    whole($7, ENVIRON["NAMED_WORD"]) { found = 1 }
    END { exit !found }' <<<"${components}"
}

# check_artifacts refuses a binary target the build downloaded
# (artifacts/<package>/<target>, but SwiftPM's own extract/) that no NOTICE
# component names, as <target>.xcframework or <target>.framework: a static
# one would ship inside the app's own binary, where check_frameworks
# can't see it.
check_artifacts() {
  local artifact target
  [[ -n "${packages}" && -n "${components}" && -d "${packages}/artifacts" ]] || return 0
  while IFS= read -r -d '' artifact; do
    target="${artifact##*/}"
    # shellcheck disable=SC2310 # named only returns a status
    if ! named "${target}.xcframework" && ! named "${target}.framework"; then
      refuse "the build downloaded the binary target ${target} (${artifact#"${packages}"/}), but no NOTICE component names ${target}.xcframework or ${target}.framework: list its component, with its license"
    fi
  done < <(find "${packages}/artifacts" -mindepth 2 -maxdepth 2 -type d -not -path "${packages}/artifacts/extract/*" -print0)
}

# check_lgpl refuses a component under the LGPL whose framework, named
# for it, the app doesn't ship: the LGPL is allowed only for a library of
# its own, which a person can replace (check-notice.sh).
check_lgpl() {
  local component license
  while IFS="${notice_separator}" read -r component _ _ license _; do
    [[ "${license}" == *LGPL-* ]] || continue
    if [[ ! -d "${app}/Contents/Frameworks/${component}.framework" ]]; then
      refuse "${component} is under the LGPL, so it ships as ${component}.framework in Contents/Frameworks, which the app doesn't hold"
    fi
  done <<<"${components}"
}

# check_checkouts refuses a package the build checked out whose license
# no NOTICE component names, in a Licenses/ folder named as SwiftPM names
# its checkout: its license would be compared with nothing, and missing
# from the app, unseen.
check_checkouts() {
  local checkout folder
  [[ -n "${packages}" && -n "${components}" ]] || return 0
  while IFS= read -r -d '' checkout; do
    folder="${checkout##*/}"
    if ! awk -F"${notice_separator}" -v path="Licenses/${folder}/" 'index($7, path) { found = 1 } END { exit !found }' \
      <<<"${components}"; then
      refuse "the build checked out ${folder}, but the NOTICE names no license of it in Licenses/${folder}/: every package the build checks out ships in the app, so its license ships too, in a folder named as its checkout (${checkout})"
    fi
  done < <(find "${packages}/checkouts" -mindepth 1 -maxdepth 1 -type d -print0)
}

# components reads a NOTICE's bulleted lines, each one component's: at the
# start of a line, "- <name> <version>", "- <name> (<note>)" or both,
# "- <name> <version> (<note>)", where the name holds no comma, parenthesis
# or "and", the version starts with a digit, and the note names no other
# component: it holds no ", ", " and " or number after a space. It prints
# "component<TAB><name>" for each, and "unreadable<TAB><number>: <line>" for
# any other line that starts, indented or not, with a bullet (-, * or +):
# one that lists two components, or ends where a list was wrapped onto the
# next line, would otherwise lose a name unseen.
#   components <notice>
components() {
  awk '
    function unreadable() { print "unreadable\t" NR ": " $0 }
    !/^[[:space:]]*[-*+]([[:space:]]|$)/ { next }
    !/^- [^ ]/ || !match(substr($0, 3), / [0-9(]/) { unreadable(); next }
    {
      name = substr($0, 3, RSTART - 1)
      rest = substr($0, RSTART + 3)
      if (name ~ /[,()]|  |(^| )and( |$)/) { unreadable(); next }
      if (rest ~ /^[0-9]/) {
        version = rest
        sub(/ .*/, "", version)
        rest = substr(rest, length(version) + 2)
        if (version !~ /^[0-9][0-9A-Za-z.+-]*$/) { unreadable(); next }
      }
      if (rest != "" && rest !~ /^[(][^()]*[)]$/) { unreadable(); next }
      if (rest ~ /, | and | [0-9]/) { unreadable(); next }
      print "component\t" name
    }' "$1"
}

# check_credits refuses an app whose About window's credits leave out a
# component the NOTICE lists, or whose NOTICE has a bulleted line that
# isn't one component's.
check_credits() {
  local notice="${resources}/Licenses/NOTICE" credits="${resources}/Credits.html" words kind value listed=0
  [[ -s "${notice}" ]] || return 0
  if [[ ! -s "${credits}" ]]; then
    refuse "no Credits.html in Contents/Resources, so the About window names no component"
    return 0
  fi
  # As the window shows it: a name wrapped onto the next line is one name.
  words="$(tr -s '[:space:]' ' ' <"${credits}")"
  while IFS=$'\t' read -r kind value; do
    if [[ "${kind}" == unreadable ]]; then
      refuse "NOTICE's line ${value%%: *} can't be read as one component, '- <name> <version>', '- <name> (<note>)' or both: ${value#*: }"
      continue
    fi
    if [[ "${words}" != *"${value}"* ]]; then
      refuse "the About window's credits (Credits.html) don't name ${value}, which the NOTICE lists"
    fi
    listed=$((listed + 1))
  done < <(components "${notice}")
  if ! grep -q -E -i -- "${lame_notice}" <<<"${words}"; then
    refuse "the About window's credits give no copyright notice for LAME (© <years> <holders>, the LAME project among them), which LAME's LGPL asks the window show"
  fi
  if ((listed == 0)); then
    refuse "the NOTICE lists no component as '- <name> <version>', '- <name> (<note>)' or both, so the credits were checked against none"
  fi
}

# check_markdown refuses Markdown anywhere in the app. A synchronized folder
# copies every file it holds that isn't code, so a CLAUDE.md beside the
# app's code would ship; the project's EXCLUDED_SOURCE_FILE_NAMES keeps
# *.md out of every target's build phases, and needs-ui-tests.sh lets a
# change to Markdown alone skip the UI suite because the app bundles none.
check_markdown() {
  local file
  while IFS= read -r -d '' file; do
    refuse "${file#"${app}"/} is Markdown, which the app mustn't bundle: the project's EXCLUDED_SOURCE_FILE_NAMES (*.md) keeps it out"
  done < <(find "${app}" -type f -name '*.md' -print0)
}

check_lame_is_its_own_library
check_lame_ffts
check_binaries
check_markdown
check_licenses
check_lgpl
check_checkouts
check_artifacts
check_frameworks
check_credits

if ((problems > 0)); then
  echo "check-release-app: ${problems} problem(s) in ${app}" >&2
  exit 1
fi
echo "check-release-app: ${app} ships LAME as its own library, without coverage or Markdown, with its licenses and credits, every framework and package in its NOTICE"
