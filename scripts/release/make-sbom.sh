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
# image's SHA-256 when one is given. Each component the NOTICE lists is a
# package with its version, its license and supplier as the NOTICE gives
# them, its source as where it downloads from, and a purl: a Swift
# package the repository pins (Packages/*/Package.resolved) by
# pkg:swift, a model the app downloads (a ModelAsset's source) by
# pkg:huggingface at its revision, other GitHub code by pkg:github, and
# anything else by pkg:generic with its download address. A component
# whose NOTICE lines name a framework in the app's Contents/Frameworks
# carries that binary's SHA-256. PracticeKit CONTAINS each component but
# a model, which it DEPENDS_ON, downloaded at run time. The repository
# read for pins and models is this one, or SBOM_ROOT's, the test's seam.
# The SBOM goes through check-sbom.sh, which fails one that doesn't hold
# what this promises (an empty version, a malformed license, two
# components with one SPDXID).
set -euo pipefail

usage() {
  sed -n '6,7p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

if (($# < 2 || $# > 3)) || [[ ! -d "$1" ]]; then
  usage
  exit 2
fi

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

# framework_binary prints the binary of the first framework in the app a
# component's lines name, through the link at the framework's top to its
# current version's (Sparkle's is B, LAME's A), or nothing.
#   framework_binary <text>
framework_binary() {
  local framework bundle
  while IFS= read -r framework; do
    bundle="${app}/Contents/Frameworks/${framework}.framework/${framework}"
    if [[ -f "${bundle}" ]]; then
      echo "${bundle}"
      return 0
    fi
  done < <(grep -o -E '[A-Za-z0-9_-]+[.]framework' <<<"$1" | sed 's/[.]framework$//')
}

# component prints one component's package as JSON, and its relationship.
#   component <name> <version> <license> <supplier> <source> <text>
component() {
  local name="$1" version="$2" license="$3" supplier="$4" source="$5" text="$6" kind=vendored binary=""
  if grep -q -x -F -- "${source}" <<<"${pinned}"; then
    kind=swift
  elif grep -q -x -F -- "${source}" <<<"${models}"; then
    kind=model
    version="$(grep -o -E '[0-9a-f]{40}' <<<"${text}" | head -n 1 || true)"
  fi
  binary="$(framework_binary "${text}")"
  jq -n -c --arg id "$(spdx_id "${name}")" --arg name "${name}" --arg version "${version}" \
    --arg license "${license}" --arg supplier "Organization: ${supplier}" --arg source "${source}" \
    --arg purl "$(purl "${name}" "${version}" "${source}" "${kind}")" --arg kind "${kind}" \
    --arg checksum "${binary:+$(sha256 "${binary}")}" '
    {
      SPDXID: $id, name: $name, versionInfo: $version, supplier: $supplier,
      downloadLocation: $source, filesAnalyzed: false,
      licenseConcluded: $license, licenseDeclared: $license, copyrightText: "NOASSERTION",
      externalRefs: [{referenceCategory: "PACKAGE-MANAGER", referenceType: "purl", referenceLocator: $purl}]
    }
    + (if $checksum == "" then {} else {checksums: [{algorithm: "SHA256", checksumValue: $checksum}]} end)
    + (if $kind == "model" then {comment: "Not in the app: downloaded at run time, with the person'"'"'s consent, at this revision, each file checked by SHA-256."} else {} end)
    | {package: ., relationship: {
        spdxElementId: "SPDXRef-PracticeKit",
        relationshipType: (if $kind == "model" then "DEPENDS_ON" else "CONTAINS" end),
        relatedSpdxElement: $id}}'
}

pinned="$(resolved_pins "${root}" | cut -d "${notice_separator}" -f 2)"
models="$(model_sources "${root}" | while IFS="${notice_separator}" read -r _ url; do
  [[ -z "${url}" ]] || model_repository "${url}"
done)"
readonly pinned models
holder="$(sed -n -E 's/^Copyright \([cC]\) [0-9-]+ (.+)$/\1/p' "${notice}" | head -n 1)"
readonly holder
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
  --arg download "${release}/PracticeKit-${app_version}.dmg" --arg dmg "${dmg_sum}" \
  --arg namespace "https://github.com/${repository}/sbom/PracticeKit-${app_version}-${dmg_sum:-$(sha256 "${notice}")}" \
  --arg created "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '
  {
    spdxVersion: "SPDX-2.3", dataLicense: "CC0-1.0", SPDXID: "SPDXRef-DOCUMENT",
    name: "PracticeKit-\($version)", documentNamespace: $namespace,
    creationInfo: {created: $created, creators: ["Tool: practicekit-make-sbom"]},
    documentDescribes: ["SPDXRef-PracticeKit"],
    packages: ([
      {
        SPDXID: "SPDXRef-PracticeKit", name: "PracticeKit", versionInfo: $version,
        supplier: $holder, downloadLocation: $download, filesAnalyzed: false,
        licenseConcluded: "MIT", licenseDeclared: "MIT", copyrightText: "NOASSERTION",
        externalRefs: [{referenceCategory: "PACKAGE-MANAGER", referenceType: "purl",
          referenceLocator: "pkg:github/\($repository | ascii_downcase)@v\($version)"}]
      }
      + (if $dmg == "" then {} else {checksums: [{algorithm: "SHA256", checksumValue: $dmg}]} end)
    ] + map(.package)),
    relationships: ([{spdxElementId: "SPDXRef-DOCUMENT", relationshipType: "DESCRIBES",
      relatedSpdxElement: "SPDXRef-PracticeKit"}] + map(.relationship))
  }' | "${here}/check-sbom.sh" ${dmg:+"${dmg}"}
