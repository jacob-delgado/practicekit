#!/usr/bin/env bash
#
# Fail unless the NOTICE lists everything the app's sources say it ships.
#
# Usage:
#   scripts/check-notice.sh
#
# Reads the repository (NOTICE_ROOT, a seam for the test, or this one), as
# git would commit it, and fails unless the NOTICE lists, as a component:
# - every package a Package.resolved of the app's packages (Packages/*)
#   pins, its Source line the pin's address and its version the pin's;
#   and a package whose Package.swift names a remote package, line breaks
#   anywhere, has a Package.resolved pinning it, by its address: no
#   registry package (.package(id:)), which has none;
# - every binary target those manifests declare, as SwiftPM evaluates
#   them: one downloaded, from under a component's Source, by an address
#   that can't climb out of it; one in the repository, named by its path;
# - every folder of vendored code in a ThirdParty/ of those packages, but
#   licenses/ (license texts), named by its path in the component's lines;
#   and nothing directly in a ThirdParty/ but its README.md, a .gitignore
#   and license texts;
# - every model the app downloads (a ModelAsset's source, its address
#   string literals joined by +), its Source line the model's repository
#   and its lines naming the revision its address pins, which it must;
#   and at least one model, as the app downloads its separation model.
# It also fails unless every component the app ships gives its version,
# and every component its license as an SPDX expression, identifiers
# joined by AND or OR ("SPDX-License-Identifier: ..."), who supplies it
# ("Supplier: ...") and where its source is ("Source: <URL>"), and unless
# each license is an allowed one: MIT, BSD-2-Clause, BSD-3-Clause, Zlib or
# Apache-2.0, or the LGPL for a component that ships as a library of its
# own, which its lines name by the component's name (<name>.framework). A license outside the
# list is approved first (CLAUDE.md, Dependencies and secrets), then
# added here.
# The built app is held to the NOTICE by check-release-app.sh.
set -euo pipefail

usage() {
  sed -n '5,6p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

if (($# > 0)); then
  usage
  exit 2
fi

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/notice.sh
source "${here}/lib/notice.sh"

root="${NOTICE_ROOT:-$(cd "${here}/.." && pwd)}"
readonly root notice="${root}/NOTICE"
readonly allowed='^(MIT|BSD-2-Clause|BSD-3-Clause|Zlib|Apache-2[.]0)$'
readonly lgpl='^LGPL-(2[.]0|2[.]1|3[.]0)-(only|or-later)$'
# What may sit directly in a ThirdParty/: its README, a .gitignore and
# license texts.
readonly third_party_files='^(README[.]md|[.]gitignore|(LICEN[CS]E|COPYING)([.-][A-Za-z0-9.-]+)?|L?GPL-[0-9.]+[.]txt)$'
# A path segment of one or two dots, which a URL resolves by climbing.
readonly dot_segment='/[.][.]?(/|[?#]|$)'

if [[ ! -s "${notice}" ]]; then
  echo "check-notice: no NOTICE at ${notice}" >&2
  exit 2
fi

problems=0
checked=0
components="$(notice_components "${notice}")"
readonly components

# refuse prints why the NOTICE fails, and counts it.
#   refuse <reason>
refuse() {
  echo "check-notice: $1" >&2
  problems=$((problems + 1))
}

# check_license refuses a license that isn't an SPDX expression
# (identifiers joined by AND or OR, its parentheses balanced), one with an
# identifier outside the allowed list, and the LGPL for a component with
# no framework of its own. The SBOM gives the expression as written.
#   check_license <name> <expression> <text>
check_license() {
  local name="$1" expression="$2" text="$3" spaced token want=identifier depth=0 well_formed=true
  local -a tokens identifiers=()
  spaced="${expression//[(]/ ( }"
  spaced="${spaced//[)]/ ) }"
  read -r -a tokens <<<"${spaced}"
  ((${#tokens[@]} > 0)) || well_formed=false
  for token in "${tokens[@]:-}"; do
    case "${want}:${token}" in
      identifier:"(") depth=$((depth + 1)) ;;
      identifier:AND | identifier:OR | identifier:WITH | identifier:")") well_formed=false ;;
      identifier:*)
        [[ "${token}" =~ ^[A-Za-z0-9.+-]+$ ]] || well_formed=false
        identifiers+=("${token}")
        want=operator
        ;;
      operator:")") depth=$((depth - 1)) ;;
      operator:AND | operator:OR | operator:WITH) want=identifier ;;
      *) well_formed=false ;;
    esac
    ((depth >= 0)) || well_formed=false
  done
  if [[ "${well_formed}" != true || "${want}" != operator ]] || ((depth != 0)); then
    refuse "${name}'s license, '${expression}', isn't an SPDX expression: identifiers joined by AND or OR, its parentheses balanced"
    return 0
  fi
  for token in "${identifiers[@]}"; do
    if [[ "${token}" =~ ${lgpl} ]]; then
      if ! grep -q -w -F -- "${name}.framework" <<<"${text}"; then
        refuse "${name} is under the LGPL but names no framework of its own (${name}.framework): the LGPL is allowed only for a library the app loads, which a person can replace"
      fi
    elif ! [[ "${token}" =~ ${allowed} ]]; then
      refuse "${name} is under ${token}, which isn't an allowed license (MIT, BSD-2-Clause, BSD-3-Clause, Zlib, Apache-2.0; the LGPL for a library of its own): approve it first, then add it to check-notice.sh"
    fi
  done
}

# check_components refuses a component without its license, supplier or
# source, or under a license not allowed.
check_components() {
  local name license supplier source text
  while IFS="${notice_separator}" read -r name _ _ license supplier source text; do
    checked=$((checked + 1))
    [[ -n "${license}" ]] || refuse "${name} has no 'SPDX-License-Identifier:' line, its license as an SPDX expression"
    [[ -n "${supplier}" ]] || refuse "${name} has no 'Supplier:' line, who supplies it"
    [[ -n "${source}" ]] || refuse "${name} has no 'Source:' line, where its source is"
    [[ -z "${license}" ]] || check_license "${name}" "${license}" "${text}"
  done <<<"${components}"
  if [[ -z "${components}" ]]; then
    refuse "the NOTICE lists no component as '- <name> <version>', so none was checked"
  fi
}

# check_pins refuses a package pinned that no component's Source names
# at the version pinned, and a package with a remote dependency that
# nothing pins.
check_pins() {
  local pins manifests resolved address version revision listed manifest
  pins="$(resolved_pins "${root}")"
  while IFS="${notice_separator}" read -r resolved address version revision; do
    [[ -n "${resolved}" ]] || continue
    checked=$((checked + 1))
    listed="$(awk -F"${notice_separator}" -v address="${address}" '$6 == address { print $1 " " $2 }' <<<"${components}")"
    if [[ -z "${listed}" ]]; then
      refuse "${resolved} pins ${address} ${version}, which no NOTICE component's Source names: list it (CLAUDE.md, Dependencies and secrets)"
    elif [[ "${listed}" != *" ${version}" ]]; then
      refuse "NOTICE lists ${listed}, but ${resolved} pins ${version}"
    fi
  done <<<"${pins}"
  manifests="$(repository_files "${root}" 'Packages/*/Package.swift')"
  while IFS= read -r manifest; do
    [[ -n "${manifest}" ]] || continue
    if tr '\n' ' ' <"${root}/${manifest}" | grep -q -E '[.]package[(][[:space:]]*id:'; then
      refuse "${manifest} depends on a package from a registry (.package(id:)), which has no address for a NOTICE Source to name: depend on it by its URL"
    fi
    if tr '\n' ' ' <"${root}/${manifest}" | grep -q -E '[.]package[(][^)]*url:' \
      && [[ ! -f "${root}/${manifest%Package.swift}Package.resolved" ]]; then
      refuse "${manifest} depends on a remote package, but no Package.resolved beside it pins one"
    fi
  done <<<"${manifests}"
}

# check_binary_targets refuses a binary target a package's manifest
# declares that the NOTICE doesn't give: prebuilt code, which a static
# target would link into the app's own binary, where check-release-app.sh
# can't see it. The manifest is read as SwiftPM evaluates it (swift
# package dump-package), so a name or an address made at run time is read
# as built; only one that names binaryTarget, as any declaring one must,
# so the rest cost nothing, and one SwiftPM can't evaluate is refused. A
# target downloaded (url:) must come from under a component's Source,
# itself or a folder below it, by an address that can't climb out of it:
# no dot segment, percent-encoded dot or slash, or backslash. One in the
# repository (path:) must be named, by its path, in a component's lines.
check_binary_targets() {
  local manifests manifest folder scratch targets name url path status
  manifests="$(repository_files "${root}" 'Packages/*/Package.swift')"
  while IFS= read -r manifest; do
    if [[ -z "${manifest}" ]] || ! grep -q -F binaryTarget "${root}/${manifest}"; then
      continue
    fi
    folder="${manifest%/Package.swift}"
    scratch="$(mktemp -d)"
    status=0
    targets="$(swift package --package-path "${root}/${folder}" --scratch-path "${scratch}" dump-package \
      | jq -r '.targets[] | select(.type == "binary") | [.name, (.url // ""), (.path // "")] | join("\u001f")')" \
      || status=$?
    rm -rf "${scratch}"
    if ((status != 0)); then
      refuse "${manifest} names binaryTarget, but SwiftPM can't evaluate it (swift package dump-package), so its binary targets weren't checked"
      continue
    fi
    while IFS="${notice_separator}" read -r name url path; do
      [[ -n "${name}" ]] || continue
      checked=$((checked + 1))
      if [[ -n "${url}" ]]; then
        check_binary_address "${manifest}" "${name}" "${url}"
      elif ! awk -F"${notice_separator}" -v path="${folder}/${path}" 'index($7, path) { found = 1 } END { exit !found }' \
        <<<"${components}"; then
        refuse "${manifest} has the binary target ${name} at ${folder}/${path}, which no NOTICE component names: list it with that path"
      fi
    done <<<"${targets}"
  done <<<"${manifests}"
}

# check_binary_address refuses a binary target's address that could
# climb out of the folder a Source gives, and one no Source gives.
#   check_binary_address <manifest> <name> <url>
check_binary_address() {
  local manifest="$1" name="$2" url="$3"
  if [[ "${url}" =~ ${dot_segment} || "${url}" =~ %2[EeFf] || "${url}" == *\\* ]]; then
    refuse "${manifest} downloads the binary target ${name} from ${url}, an address with a dot segment, a percent-encoded dot or slash, or a backslash, which could climb out of the folder a Source gives: write it plainly"
  elif ! awk -F"${notice_separator}" -v url="${url}" \
    '$6 != "" && (url == $6 || index(url, $6 "/") == 1) { found = 1 } END { exit !found }' \
    <<<"${components}"; then
    refuse "${manifest} downloads the binary target ${name} from ${url}, which no NOTICE component's Source gives: list it (CLAUDE.md, Dependencies and secrets)"
  fi
}

# check_vendored refuses a folder of vendored code no component names,
# and a file directly in a ThirdParty/ but its README.md, a .gitignore and
# license texts: code there would be in no folder for a component to name.
check_vendored() {
  local folders folder loose file
  folders="$(vendored_folders "${root}")"
  loose="$(repository_files "${root}" 'Packages/*/ThirdParty/*' \
    | awk -F/ -v allowed="${third_party_files}" 'NF == 4 && $4 !~ allowed')"
  while IFS= read -r file; do
    [[ -n "${file}" ]] || continue
    refuse "${file} is directly in ThirdParty/, where only README.md and license texts go: vendor code in a folder of its own, which a NOTICE component names"
  done <<<"${loose}"
  while IFS= read -r folder; do
    [[ -n "${folder}" ]] || continue
    checked=$((checked + 1))
    if ! awk -F"${notice_separator}" -v folder="${folder}/" 'index($7, folder) { found = 1 } END { exit !found }' \
      <<<"${components}"; then
      refuse "${folder} is vendored code no NOTICE component names: list it with that path"
    fi
  done <<<"${folders}"
}

# check_models refuses a model the app downloads that no component's
# Source and revision name, a model whose source can't be read, and
# finding none: the app downloads its separation model, so a reader that
# finds no model has missed it.
check_models() {
  local places file url repository revision
  places="$(model_sources "${root}")"
  models=""
  if [[ -z "${places}" ]]; then
    refuse "found no model the app downloads (a ModelAsset in the packages' sources), though it downloads its separation model: if it no longer does, take this floor out of check-notice.sh"
    return 0
  fi
  while IFS="${notice_separator}" read -r file url; do
    checked=$((checked + 1))
    if [[ -z "${url}" ]]; then
      refuse "${file} makes a ModelAsset whose source isn't string literals joined by +, which the gate can't read: write its address so"
      continue
    fi
    repository="$(model_repository "${url}")"
    revision="$(model_revision "${url}")"
    models+="${repository}"$'\n'
    if [[ -z "${revision}" ]]; then
      refuse "the app downloads ${repository} at no pinned revision: pin it, a commit of 40 hexadecimal digits in its address (${url})"
      continue
    fi
    if ! awk -F"${notice_separator}" -v repository="${repository}" -v revision="${revision}" \
      '$6 == repository && index($7, revision) { found = 1 } END { exit !found }' <<<"${components}"; then
      refuse "the app downloads ${repository} at ${revision}, which no NOTICE component's Source and revision name (${url})"
    fi
  done <<<"${places}"
}

# check_versions refuses a component the app ships with no version: the
# SBOM names each at its version. A model's is the revision it is
# downloaded at.
check_versions() {
  local name version source
  while IFS="${notice_separator}" read -r name version _ _ _ source _; do
    [[ -n "${name}" && -z "${version}" ]] || continue
    if ! grep -q -x -F -- "${source}" <<<"${models}"; then
      refuse "${name} gives no version ('- <name> <version>'), which the SBOM names it at"
    fi
  done <<<"${components}"
}

# check_license_texts refuses a component the app ships that names no
# license text in it (In the app: Licenses/<folder>/<file>): the app's
# Acknowledgments window shows a component only with its texts, and
# check-release-app.sh finds the texts it names. A model ships no text.
check_license_texts() {
  local name source text paths
  while IFS="${notice_separator}" read -r name _ _ _ _ source text; do
    [[ -n "${name}" ]] || continue
    if grep -q -x -F -- "${source}" <<<"${models}"; then
      continue
    fi
    paths="$(notice_license_paths <<<"${text}")"
    if [[ -z "${paths}" ]]; then
      refuse "${name} names no license text in the app ('In the app: Licenses/<folder>/<file>'), which the Acknowledgments window shows it with"
    fi
  done <<<"${components}"
}

models=""
check_components
shipped_before="${checked}"
check_pins
check_binary_targets
check_vendored
check_models
check_versions
check_license_texts
if ((checked == shipped_before)); then
  refuse "found no package, vendored code or model the app ships, so nothing was checked"
fi

if ((problems > 0)); then
  echo "check-notice: ${problems} problem(s) in ${notice}" >&2
  exit 1
fi
echo "check-notice: NOTICE lists every package, vendored folder and model the app ships, each under an allowed license"
