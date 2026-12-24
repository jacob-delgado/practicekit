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
# - no binary in the app carries code-coverage instrumentation (an
#   __LLVM_COV segment or an __llvm_prf_* section), which counts every call
#   the app makes and may write a profile when it quits;
# - Contents/Resources/Licenses holds the NOTICE, and every license text it
#   names there (Licenses/<component>/<file>).
# Given source-packages, the folder of the build's package checkouts
# (DerivedData's SourcePackages), a license text copied from a package must
# also match that package's own, so a version whose license changed can't
# ship with the old one.
set -euo pipefail

usage() {
  sed -n '5,6p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

if (($# < 1 || $# > 2)) || [[ ! -d "$1" ]]; then
  usage
  exit 2
fi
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

problems=0

# refuse prints why the app fails, and counts it.
#   refuse <reason>
refuse() {
  echo "check-release-app: $1" >&2
  problems=$((problems + 1))
}

# check_lame_is_its_own_library refuses an app whose LAME isn't the
# framework its executable loads.
check_lame_is_its_own_library() {
  if [[ ! -f "${lame}" ]]; then
    refuse "no LAME.framework in Contents/Frameworks: LAME must ship as a library of its own (NOTICE)"
  elif ! xcrun nm -U -j "${lame}" | grep -q -x '_lame_init'; then
    refuse "LAME.framework doesn't define lame_init, so it isn't LAME"
  fi
  if ! xcrun otool -L "${executable}" | grep -q -F "	${lame_install_name} ("; then
    refuse "Contents/MacOS/${name} doesn't load ${lame_install_name}"
  fi
}

# check_binary refuses a binary with coverage instrumentation, or with
# LAME's code in it when it isn't LAME's own.
#   check_binary <file>
check_binary() {
  local file="$1" relative="${1#"${app}"/}" load_commands symbols
  load_commands="$(xcrun otool -l "${file}")"
  if grep -q -E 'segname __LLVM_COV|sectname __llvm_prf_' <<<"${load_commands}"; then
    refuse "${relative} carries code-coverage instrumentation (__LLVM_COV, __llvm_prf_*)"
  fi
  [[ "${file}" != "${lame}" ]] || return 0
  symbols="$(xcrun nm -U -j "${file}")"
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
# that differs from the package's own it was copied from.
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
  original="${packages}/checkouts/${component}/${file}"
  if [[ -f "${original}" ]] && ! cmp -s "${original}" "${resources}/${path}"; then
    refuse "${path} isn't the ${component} package's ${file} as built (${original}): copy that over the repository's copy"
  fi
}

# check_licenses refuses an app without its NOTICE, or without a license
# text the NOTICE names.
check_licenses() {
  local notice="${resources}/Licenses/NOTICE" path named=0
  if [[ ! -s "${notice}" ]]; then
    refuse "no NOTICE in Contents/Resources/Licenses"
    return 0
  fi
  while IFS= read -r path; do
    check_license "${path}"
    named=$((named + 1))
  done < <(grep -o -E 'Licenses/[A-Za-z0-9._-]+/[A-Za-z0-9_-]+([.][A-Za-z0-9_-]+)*' "${notice}" | sort -u)
  if ((named == 0)); then
    refuse "the NOTICE names no license text in Licenses/, so none was checked"
  fi
}

check_lame_is_its_own_library
check_binaries
check_licenses

if ((problems > 0)); then
  echo "check-release-app: ${problems} problem(s) in ${app}" >&2
  exit 1
fi
echo "check-release-app: ${app} ships LAME as its own library, without coverage, with its licenses"
