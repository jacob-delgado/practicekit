#!/usr/bin/env bash
#
# Print the SBOM of a built app: what it ships, with licenses, as SPDX 2.3
# JSON.
#
# Usage:
#   scripts/release/make-sbom.sh <app> <owner/repository> [dmg]
#
# Made from what the app ships, never from a scan of the repository: the
# NOTICE inside the app (Contents/Resources/Licenses), which
# check-notice.sh holds to every package, vendored folder and model the
# sources ship, and check-release-app.sh to the app's frameworks and
# package checkouts. Its root is PracticeKit at the app's version, under
# the MIT License its own LICENSE gives, supplied by the NOTICE's
# copyright holder, at its release's download address, with the disk
# image's SHA-256 when one is given, and its copyright as the NOTICE gives
# it. The SBOM's creators are this script, named for the commit it ran
# from (SBOM_ROOT's), and the copyright holder, its author. Each
# component the NOTICE lists is a package with its version, its license
# and supplier as the NOTICE gives them, its source as where it downloads
# from, and a purl: a Swift package the repository pins
# (Packages/*/Package.resolved) by pkg:swift, a model the app downloads
# (a component sourced on huggingface.co, notice_models) by
# pkg:huggingface at the one revision its lines name, other
# GitHub code by pkg:github, and anything else by pkg:generic with its
# download address. A checksum is
# always of what its element names: vendored code's package downloads
# from the tarball its ThirdParty README pins, with that SHA-256; a
# framework the app ships (one a component's lines name in
# Contents/Frameworks) is a file of its own, with its SHA-1 and SHA-256,
# which its package GENERATES. A Swift package's source information gives
# the revision Package.resolved pins; a component the NOTICE says is
# modified says so. PracticeKit CONTAINS each component and file but
# a model, which it DEPENDS_ON, downloaded at run time. The repository
# read for pins is this one, or SBOM_ROOT's, the test's seam.
# The SBOM goes through check-sbom.sh, which fails one that doesn't hold
# what this promises (an empty version, a malformed license, two
# components with one SPDXID). Both run the jq JQ names, if it names one.
set -euo pipefail

usage() {
  sed -n '6,7p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

if (($# < 2 || $# > 3)) || [[ ! -d "$1" ]]; then
  usage
  exit 2
fi

# jq runs the jq JQ names, or the first on PATH: the release names
# macOS's own, so no tool from outside the runner's system reads what the
# app ships.
jq() {
  command "${JQ:-jq}" "$@"
}

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/notice.sh
source "${here}/../lib/notice.sh"

readonly app="${1%/}" repository="$2" dmg="${3:-}"
readonly root="${SBOM_ROOT:-$(cd "${here}/../.." && pwd)}"
readonly licenses="${app}/Contents/Resources/Licenses"
readonly notice="${licenses}/NOTICE"

if [[ ! -s "${notice}" ]]; then
  echo "make-sbom: no NOTICE in ${licenses}" >&2
  exit 2
fi
if [[ -n "${dmg}" && ! -f "${dmg}" ]]; then
  echo "make-sbom: no disk image at ${dmg}" >&2
  exit 2
fi
if ! app_version="$(plutil -extract CFBundleShortVersionString raw -o - "${app}/Contents/Info.plist" 2>/dev/null)"; then
  echo "make-sbom: ${app}'s Info.plist gives no version" >&2
  exit 2
fi
readonly app_version
if [[ "$(head -n 1 "${licenses}/LICENSE" 2>/dev/null)" != "MIT License" ]]; then
  echo "make-sbom: Contents/Resources/Licenses/LICENSE isn't the MIT License, which the SBOM says PracticeKit is under" >&2
  exit 1
fi

# sha256 prints a file's SHA-256.
#   sha256 <file>
sha256() {
  shasum -a 256 "$1" | cut -d' ' -f1
}

# spdx_id prints an SPDX identifier for a package named so.
#   spdx_id <name>
spdx_id() {
  printf 'SPDXRef-Package-%s' "$(tr -c 'A-Za-z0-9.\n-' '-' <<<"$1")"
}

# purl prints a package's purl from where its source is: a Swift package
# pinned, a model, GitHub, or a generic package with its download address.
#   purl <name> <version> <source> <kind>
purl() {
  local name="$1" version="$2" source="$3" kind="$4" path
  path="${source#https://}"
  case "${kind}" in
    swift) echo "pkg:swift/${path}@${version}" ;;
    model) echo "pkg:huggingface/${path#*/}@${version}" ;;
    *)
      if [[ "${path}" == github.com/*/* ]]; then
        path="${path#github.com/}"
        echo "pkg:github/$(tr '[:upper:]' '[:lower:]' <<<"${path}")@${version}"
      else
        printf 'pkg:generic/%s@%s?download_url=%s\n' \
          "$(tr '[:upper:] ' '[:lower:]-' <<<"${name}")" "${version}" "$(jq -r -n --arg url "${source}" '$url | @uri')"
      fi
      ;;
  esac
}

# framework_binary prints the path in the app of the binary of the first
# framework a component's lines name, its links resolved (Sparkle's
# version is B, LAME's A), or nothing.
#   framework_binary <text>
framework_binary() {
  local framework binary
  while IFS= read -r framework; do
    binary="${app}/Contents/Frameworks/${framework}.framework/${framework}"
    if [[ -f "${binary}" ]]; then
      binary="$(realpath "${binary}")"
      echo "${binary#"${app_path}"/}"
      return 0
    fi
  done < <(grep -o -E '[A-Za-z0-9_-]+[.]framework' <<<"$1" | sed 's/[.]framework$//')
}

# tarball prints the address and SHA-256 of the tarball a ThirdParty
# README of the app's packages pins for a component at its version, from
# its table's row "| <name> | <version> | ... | [...](<address>) |
# `<SHA-256>` |", or nothing.
#   tarball <name> <version>
tarball() {
  local readme
  while IFS= read -r readme; do
    [[ -n "${readme}" ]] || continue
    awk -F'|' -v name="$1" -v version="$2" -v US="${notice_separator}" '
      function trim(text) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", text); return text }
      NF >= 6 && trim($2) == name && trim($3) == version {
        address = sum = ""
        if (match($5, /[(]https?:[^)]+[)]/)) address = substr($5, RSTART + 1, RLENGTH - 2)
        if (match($6, /[0-9a-f]+/) && RLENGTH == 64) sum = substr($6, RSTART, RLENGTH)
        if (address != "" && sum != "") { print address US sum; exit }
      }' "${root}/${readme}"
  done <<<"${readmes}"
}

# component prints one component as JSON: its package, the file of its
# binary in the app if it has one, and their relationships. A package's
# checksum is of what its download location gives: the tarball a
# ThirdParty README pins for vendored code. A binary the app ships is a
# file of its own, with its SHA-1 and SHA-256, which the package
# GENERATES and PracticeKit CONTAINS. Its source information says the
# revision a Swift package is pinned at, and that a component the NOTICE
# says is modified was built with PracticeKit's changes.
#   component <name> <version> <license> <supplier> <source> <text>
component() {
  local name="$1" version="$2" license="$3" supplier="$4" source="$5" text="$6"
  local kind=vendored download="$5" sum="" source_info="" binary pin found model
  pin="$(awk -F"${notice_separator}" -v address="${source}" '$2 == address { print $1 " at revision " $3; exit }' \
    <<<"${pinned}")"
  model="$(awk -F"${notice_separator}" -v address="${source}" '$1 == address { print "model" FS $2; exit }' \
    <<<"${models}")"
  if [[ -n "${pin}" ]]; then
    kind=swift
    source_info="Pinned by ${pin}."
  elif [[ -n "${model}" ]]; then
    kind=model
    version="${model#*"${notice_separator}"}"
  else
    found="$(tarball "${name}" "${version}")"
    if [[ -n "${found}" ]]; then
      download="${found%"${notice_separator}"*}"
      sum="${found#*"${notice_separator}"}"
    fi
  fi
  if grep -q -i -E '(^| )is modified' <<<"${text}"; then
    source_info="Modified: built from this source with PracticeKit's changes, which the NOTICE lists and PracticeKit's repository publishes at each release's tag."
  fi
  binary="$(framework_binary "${text}")"
  jq -n -c --arg id "$(spdx_id "${name}")" --arg file_id "SPDXRef-File-$(tr -c 'A-Za-z0-9.\n-' '-' <<<"${name}")" \
    --arg name "${name}" --arg version "${version}" --arg license "${license}" \
    --arg supplier "Organization: ${supplier}" --arg download "${download}" --arg sum "${sum}" \
    --arg purl "$(purl "${name}" "${version}" "${source}" "${kind}")" --arg kind "${kind}" \
    --arg source_info "${source_info}" --arg binary "${binary}" \
    --arg binary_sha1 "${binary:+$(shasum -a 1 "${app}/${binary}" | cut -d' ' -f1)}" \
    --arg binary_sha256 "${binary:+$(sha256 "${app}/${binary}")}" '
    {
      package: ({
        SPDXID: $id, name: $name, versionInfo: $version, supplier: $supplier,
        downloadLocation: $download, filesAnalyzed: false,
        licenseConcluded: $license, licenseDeclared: $license, copyrightText: "NOASSERTION",
        externalRefs: [{referenceCategory: "PACKAGE-MANAGER", referenceType: "purl", referenceLocator: $purl}]
      }
      + (if $sum == "" then {} else {checksums: [{algorithm: "SHA256", checksumValue: $sum}]} end)
      + (if $source_info == "" then {} else {sourceInfo: $source_info} end)
      + (if $kind == "model" then {comment: "Not in the app: downloaded at run time, with the person'"'"'s consent, at this revision, each file checked by SHA-256."} else {} end)),
      files: (if $binary == "" then [] else [{
        SPDXID: $file_id, fileName: "./\($binary)",
        checksums: [{algorithm: "SHA1", checksumValue: $binary_sha1}, {algorithm: "SHA256", checksumValue: $binary_sha256}],
        licenseConcluded: $license, copyrightText: "NOASSERTION"
      }] end),
      relationships: ([{
        spdxElementId: "SPDXRef-PracticeKit",
        relationshipType: (if $kind == "model" then "DEPENDS_ON" else "CONTAINS" end),
        relatedSpdxElement: $id}]
        + (if $binary == "" then [] else [
          {spdxElementId: $id, relationshipType: "GENERATES", relatedSpdxElement: $file_id},
          {spdxElementId: "SPDXRef-PracticeKit", relationshipType: "CONTAINS", relatedSpdxElement: $file_id}
        ] end))
    }'
}

pinned="$(resolved_pins "${root}" | cut -d "${notice_separator}" -f 1,2,4)"
readmes="$(repository_files "${root}" 'Packages/*/ThirdParty/README.md')"
app_path="$(realpath "${app}")"
models="$(notice_models "${notice}")"
readonly pinned models readmes app_path
copyright="$(grep -m 1 -E '^Copyright \([cC]\) [0-9-]+ .+$' "${notice}" || true)"
holder="$(sed -E 's/^Copyright \([cC]\) [0-9-]+ //' <<<"${copyright}")"
readonly copyright holder
if ! commit="$(git -C "${root}" rev-parse --short=12 --verify --quiet HEAD)"; then
  echo "make-sbom: ${root} has no commit to name this script's version by" >&2
  exit 1
fi
readonly commit
if [[ -z "${holder}" ]]; then
  echo "make-sbom: the NOTICE gives PracticeKit no 'Copyright (c) <year> <holder>' line" >&2
  exit 1
fi

components="$(notice_components "${notice}")"
readonly components
parts=()
while IFS="${notice_separator}" read -r name version _ license supplier source text; do
  [[ -n "${name}" ]] || continue
  parts+=("$(component "${name}" "${version}" "${license}" "${supplier}" "${source}" "${text}")")
done <<<"${components}"
if ((${#parts[@]} == 0)); then
  echo "make-sbom: the NOTICE lists no component" >&2
  exit 1
fi

readonly release="https://github.com/${repository}/releases/download/v${app_version}"
dmg_sum="${dmg:+$(sha256 "${dmg}")}"
printf '%s\n' "${parts[@]}" | jq -s \
  --arg version "${app_version}" --arg repository "${repository}" --arg holder "Person: ${holder}" \
  --arg copyright "${copyright}" --arg tool "Tool: practicekit-make-sbom-${commit}" \
  --arg download "${release}/PracticeKit-${app_version}.dmg" --arg dmg "${dmg_sum}" \
  --arg namespace "https://github.com/${repository}/sbom/PracticeKit-${app_version}-${dmg_sum:-$(sha256 "${notice}")}" \
  --arg created "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '
  {
    spdxVersion: "SPDX-2.3", dataLicense: "CC0-1.0", SPDXID: "SPDXRef-DOCUMENT",
    name: "PracticeKit-\($version)", documentNamespace: $namespace,
    creationInfo: {created: $created, creators: [$tool, $holder]},
    documentDescribes: ["SPDXRef-PracticeKit"],
    packages: ([
      {
        SPDXID: "SPDXRef-PracticeKit", name: "PracticeKit", versionInfo: $version,
        supplier: $holder, downloadLocation: $download, filesAnalyzed: false,
        licenseConcluded: "MIT", licenseDeclared: "MIT", copyrightText: $copyright,
        externalRefs: [{referenceCategory: "PACKAGE-MANAGER", referenceType: "purl",
          referenceLocator: "pkg:github/\($repository | ascii_downcase)@v\($version)"}]
      }
      + (if $dmg == "" then {} else {checksums: [{algorithm: "SHA256", checksumValue: $dmg}]} end)
    ] + map(.package)),
    files: map(.files[]),
    relationships: ([{spdxElementId: "SPDXRef-DOCUMENT", relationshipType: "DESCRIBES",
      relatedSpdxElement: "SPDXRef-PracticeKit"}] + map(.relationships[]))
  }' | "${here}/check-sbom.sh" ${dmg:+"${dmg}"}
