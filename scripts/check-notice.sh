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
#   and every package their manifests depend on by URL, pinned by the
#   Package.resolved beside the manifest; none from a registry or a git
#   repository on this Mac, which have no address for a Source to name;
#   and no package the app's Xcode project adds itself but one of those
#   (a remote one would be pinned where no gate reads);
# - every binary target those manifests declare: one downloaded, from
#   under a component's Source, by an address that can't climb out of
#   it; one in the repository, named by its path;
# - every folder of vendored code in a ThirdParty/ of those packages, but
#   licenses/ (license texts), named by its path in the component's lines;
#   and nothing directly in a ThirdParty/ but its README.md, a .gitignore
#   and license texts;
# - every model it lists (a component whose Source is on huggingface.co)
#   naming one revision, the commit the app downloads it at; that it
#   lists every model the app downloads is SeparationTests'
#   ModelNoticeTests' to check.
# It also fails unless every component the app ships gives its version,
# and every component its license as an SPDX expression, identifiers
# joined by AND or OR ("SPDX-License-Identifier: ..."), who supplies it
# ("Supplier: ...") and where its source is ("Source: <URL>"), and unless
# each license is an allowed one: MIT, BSD-2-Clause, BSD-3-Clause, Zlib or
# Apache-2.0, or the LGPL for a component that ships as a library of its
# own, which its lines name by the component's name (<name>.framework). A license outside the
# list is approved first (CLAUDE.md, Dependencies and secrets), then
# added here.
# The manifests are read as SwiftPM evaluates them (swift package
# dump-package), whichever it chooses (a Package@swift-<version>.swift
# too), so the gate runs each manifest's code, in SwiftPM's sandbox, as
# a build of the package would.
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
# A binary target's address: on https, written in these characters
# alone, so no percent-encoding, backslash or space can hide a way out of
# the folder a Source gives (spelled out, as a range's meaning can follow
# the locale); and with no path segment of one or two dots, which a URL
# resolves by climbing.
readonly address_characters='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._~/-'
readonly dot_segment='/[.][.]?(/|$)'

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
# at the version pinned.
check_pins() {
  local pins resolved address version revision listed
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
}

# check_manifests reads each package's manifest (Packages/<name>) as
# SwiftPM evaluates it, and refuses one SwiftPM can't evaluate, whose
# dependencies and binary targets would go unchecked.
check_manifests() {
  local manifests manifest folder scratch dump status
  manifests="$(repository_files "${root}" 'Packages/*/Package.swift' | awk -F/ 'NF == 3')"
  while IFS= read -r manifest; do
    [[ -n "${manifest}" ]] || continue
    folder="${manifest%/Package.swift}"
    scratch="$(mktemp -d)"
    status=0
    dump="$(swift package --package-path "${root}/${folder}" --scratch-path "${scratch}" dump-package)" \
      || status=$?
    rm -rf "${scratch}"
    if ((status != 0)); then
      refuse "SwiftPM can't evaluate ${folder}'s manifest (swift package dump-package), so its dependencies and binary targets weren't checked"
      continue
    fi
    check_dependencies "${folder}" "${dump}"
    check_binary_targets "${folder}" "${dump}"
  done <<<"${manifests}"
}

# check_projects refuses a package the app's Xcode project adds itself
# (the packages list of a project.xcproj at the repository's root) but a
# local one in Packages/<name>: a remote one is pinned in the
# workspace's Package.resolved, and a local one elsewhere has a
# manifest, neither of which the gate reads. plutil reads the project as
# Xcode writes it, JSON with trailing commas.
check_projects() {
  local projects project entries entry kind
  projects="$(repository_files "${root}" '*.xcodeproj/project.xcproj' | awk -F/ 'NF == 2')"
  while IFS= read -r project; do
    [[ -n "${project}" ]] || continue
    if ! entries="$(plutil -convert json -o - "${root}/${project}" | jq -c '.packages // [] | .[]')"; then
      refuse "plutil can't read ${project}, so the packages it adds to the app weren't checked"
      continue
    fi
    while IFS= read -r entry; do
      [[ -n "${entry}" ]] || continue
      if jq -e '[.. | strings] | any(test("[[:cntrl:]]"))' <<<"${entry}" >/dev/null; then
        refuse "${project} adds a package whose fields hold a control character: ${entry}"
        continue
      fi
      kind="$(jq -r '.kind // ""' <<<"${entry}")"
      if [[ "${kind}" == remote ]]; then
        refuse "${project} adds the remote package $(jq -r '.repository // ""' <<<"${entry}") to the app, pinned in the workspace's Package.resolved, which no gate reads: depend on it from a package in Packages/, whose Package.resolved this gate holds to the NOTICE"
      elif [[ "${kind}" != local ]]; then
        refuse "${project} adds a package of the kind '${kind}', which this gate doesn't know how to check"
      elif ! jq -e '.path | type == "string" and test("^Packages/[A-Za-z0-9_-][A-Za-z0-9._-]*$")' <<<"${entry}" >/dev/null; then
        refuse "${project} adds the local package $(jq -r '.path // ""' <<<"${entry}"), outside Packages/, whose manifest this gate doesn't read: move it into Packages/"
      fi
    done <<<"${entries}"
  done <<<"${projects}"
}

# check_dependencies refuses a package a manifest depends on from a
# registry or a git repository on this Mac, which no Source could name,
# and one by URL that the Package.resolved beside the manifest doesn't
# pin, as SwiftPM's dump of the manifest gives them.
#   check_dependencies <folder> <dump>
check_dependencies() {
  local folder="$1" dump="$2" dependencies dependency fields pinned kind address
  dependencies="$(jq -c '.dependencies[] | to_entries[] | .key as $kind | .value[]
    | if $kind == "registry" then ["registry", .identity]
      elif $kind == "sourceControl" then
        if .location.remote then (.location.remote[] | ["remote", .urlString]) else ["local", (.location.local[0] // .identity)] end
      elif $kind == "fileSystem" then empty
      else [$kind, (.identity // "")] end' <<<"${dump}")"
  pinned="$(resolved_pins "${root}" | awk -F"${notice_separator}" -v file="${folder}/Package.resolved" '$1 == file { print $2 }')"
  while IFS= read -r dependency; do
    [[ -n "${dependency}" ]] || continue
    # shellcheck disable=SC2310 # record_fields is one jq, its status the answer
    if ! fields="$(record_fields "${dependency}")"; then
      refuse "${folder}'s manifest has a dependency whose fields hold a control character: ${dependency}"
      continue
    fi
    IFS="${notice_separator}" read -r kind address <<<"${fields}"
    case "${kind}" in
      registry)
        refuse "${folder}'s manifest depends on ${address} from a registry, which has no address for a NOTICE Source to name: depend on it by its URL"
        ;;
      local)
        refuse "${folder}'s manifest depends on ${address}, a git repository on this Mac, which no NOTICE Source can name: depend on it by its URL"
        ;;
      remote)
        address="$(source_url "${address}")"
        if ! grep -q -x -F -- "${address}" <<<"${pinned}"; then
          refuse "${folder}'s manifest depends on ${address}, which no Package.resolved beside it pins: resolve the package and commit its Package.resolved"
        fi
        ;;
      *)
        refuse "${folder}'s manifest depends on ${address} as SwiftPM names a ${kind} dependency, which the gate doesn't know how to check"
        ;;
    esac
  done <<<"${dependencies}"
}

# check_binary_targets refuses a binary target a manifest declares that
# the NOTICE doesn't give: prebuilt code, which a static target would
# link into the app's own binary, where check-release-app.sh can't see
# it. A target downloaded (url:) must come from under a component's
# Source, itself or a folder below it, by a plain address that can't
# climb out of it (address_characters, dot_segment). One in the repository
# (path:) must be named, by its whole path, in a component's lines.
#   check_binary_targets <folder> <dump>
check_binary_targets() {
  local folder="$1" dump="$2" targets target fields name url path
  targets="$(jq -c '.targets[] | select(.type == "binary") | [.name, (.url // ""), (.path // "")]' <<<"${dump}")"
  while IFS= read -r target; do
    [[ -n "${target}" ]] || continue
    checked=$((checked + 1))
    # shellcheck disable=SC2310 # record_fields is one jq, its status the answer
    if ! fields="$(record_fields "${target}")"; then
      refuse "${folder}'s manifest has a binary target whose name, address or path holds a control character: ${target}"
      continue
    fi
    IFS="${notice_separator}" read -r name url path <<<"${fields}"
    if [[ -z "${name}" ]]; then
      refuse "${folder}'s manifest has a binary target with no name: ${target}"
      continue
    fi
    # shellcheck disable=SC2310 # names_path only returns a status
    if [[ -n "${url}" ]]; then
      check_binary_address "${folder}'s manifest" "${name}" "${url}"
    elif ! names_path "${folder}/${path}"; then
      refuse "${folder}'s manifest has the binary target ${name} at ${folder}/${path}, which no NOTICE component names: list it with that path"
    fi
  done <<<"${targets}"
}

# names_path passes when a NOTICE component's lines name the path given
# whole: not inside a longer path, though a sentence may end after it.
#   names_path <path>
names_path() {
  NAMED_PATH="$1" awk -F"${notice_separator}" '
    function whole(text, path,    from, at, start, before, after) {
      for (from = 1; (at = index(substr(text, from), path)) > 0; from += at) {
        start = from + at - 1
        before = start > 1 ? substr(text, start - 1, 1) : " "
        after = substr(text, start + length(path), 2)
        if (before ~ /[A-Za-z0-9._~+\/-]/) continue
        if (after == "" || after ~ /^([\/[:space:],;:)]|[.]([[:space:]]|$))/) return 1
      }
      return 0
    }
    whole($7, ENVIRON["NAMED_PATH"]) { found = 1 }
    END { exit !found }' <<<"${components}"
}

# check_binary_address refuses a binary target's address that isn't
# plain, or could climb out of the folder a Source gives, and one no
# Source gives.
#   check_binary_address <manifest> <name> <url>
check_binary_address() {
  local manifest="$1" name="$2" url="$3"
  if [[ "${url}" != https://?* || "${url#https://}" == *[!${address_characters}]* ]]; then
    refuse "${manifest} downloads the binary target ${name} from ${url}, an address with a character other than letters, digits and . _ ~ / -, or not on https: (a percent sign, a backslash, a space), which could climb out of the folder a Source gives: write it plainly"
  elif [[ "${url}" =~ ${dot_segment} ]]; then
    refuse "${manifest} downloads the binary target ${name} from ${url}, an address with a dot segment, which could climb out of the folder a Source gives: write it plainly"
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

# check_models refuses a model the NOTICE lists (a component whose
# Source is on huggingface.co) whose lines name no one revision, the
# commit the app downloads it at, which the SBOM names it at. That the
# NOTICE lists every model the app downloads, at the commit its address
# pins, is SeparationTests' ModelNoticeTests' to check: the compiler
# holds every model to ModelAsset.swift, which no reader here could.
check_models() {
  local listed source revision
  listed="$(notice_models "${notice}")"
  models=""
  while IFS="${notice_separator}" read -r source revision; do
    [[ -n "${source}" ]] || continue
    models+="${source}"$'\n'
    if [[ -z "${revision}" ]]; then
      refuse "the model from ${source} names no one revision, the commit (40 hexadecimal digits) the app downloads it at, which the SBOM names it at"
    fi
  done <<<"${listed}"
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
check_manifests
check_projects
check_vendored
check_models
check_versions
check_license_texts
if ((checked == shipped_before)); then
  refuse "found no package or vendored code the app ships, so nothing was checked"
fi

if ((problems > 0)); then
  echo "check-notice: ${problems} problem(s) in ${notice}" >&2
  exit 1
fi
echo "check-notice: NOTICE lists every package and vendored folder the app ships, each under an allowed license, and each model at one revision"
