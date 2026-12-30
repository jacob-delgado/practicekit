#!/usr/bin/env bash
#
# Print an SBOM unchanged, or fail, saying why, unless it holds what
# make-sbom.sh promises.
#
# Usage:
#   scripts/release/check-sbom.sh [dmg] < sbom.spdx.json
#
# Reads an SPDX 2.3 JSON SBOM on standard input and fails unless:
# - it isn't empty;
# - it is SPDX 2.3, under CC0-1.0, with a namespace, the UTC time it was
#   made (YYYY-MM-DDThh:mm:ssZ) and a creator, each Tool:, Person: or
#   Organization: and a name;
# - every package has its version, supplier, download location and
#   licenses, none empty, its supplier Person: or Organization: and a
#   name, or NOASSERTION, and each license is an SPDX expression:
#   identifiers joined by AND, OR or WITH, its parentheses balanced;
# - every purl is pkg:<type>/<name>@<version>, its version not empty;
# - every SHA-256 is 64 hexadecimal digits, and every SHA-1 40; and every
#   file has its path in the app (./...) and a SHA-1, as SPDX asks;
# - every SPDXID is SPDXRef- and letters, digits, dots or hyphens, no
#   two elements share one, and every relationship names elements the
#   SBOM holds;
# - PracticeKit CONTAINS or DEPENDS_ON every other package, and a
#   package under the LGPL GENERATES a file the SBOM holds, the binary of
#   its framework in the app: make-sbom.sh's readers run where a failure
#   reads as nothing, so the file's absence is how one shows;
# - given the disk image, PracticeKit's checksum is its SHA-256.
# What a validator such as spdx-tools would check of this SBOM beyond the
# shape of its JSON, without adding one: make-sbom.sh fills one fixed
# template from the NOTICE, so these are the ways it can go wrong.
set -euo pipefail

usage() {
  sed -n '6,7p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

if (($# > 1)); then
  usage
  exit 2
fi
# jq runs the jq JQ names, or the first on PATH: the release names
# macOS's own, so no tool from outside the runner's system reads what the
# app ships.
jq() {
  command "${JQ:-jq}" "$@"
}

readonly dmg="${1:-}"
if [[ -n "${dmg}" && ! -f "${dmg}" ]]; then
  echo "check-sbom: no disk image at ${dmg}" >&2
  exit 2
fi
dmg_sum=""
if [[ -n "${dmg}" ]]; then
  dmg_sum="$(shasum -a 256 "${dmg}" | cut -d' ' -f1)"
fi
readonly dmg_sum

# The jq program prints each way the SBOM fails, one to a line.
# shellcheck disable=SC2016 # jq's $variables, not bash's
readonly program='
  def present: type == "string" and length > 0;
  def tokens: gsub("[(]"; " ( ") | gsub("[)]"; " ) ") | [splits(" +")] | map(select(length > 0));
  def expression:
    (. == "NOASSERTION" or . == "NONE") or (tokens
      | reduce .[] as $token ({want: "identifier", depth: 0, ok: (length > 0)};
        if .ok | not then .
        elif .want == "identifier" then
          if $token == "(" then .depth += 1
          elif ($token | IN("AND", "OR", "WITH", ")")) then .ok = false
          elif ($token | test("^[A-Za-z0-9.+-]+$")) then .want = "operator"
          else .ok = false end
        elif $token == ")" then .depth -= 1 | if .depth < 0 then .ok = false else . end
        elif ($token | IN("AND", "OR", "WITH")) then .want = "identifier"
        else .ok = false end)
      | .ok and .want == "operator" and .depth == 0);
  (.packages // []) as $packages
  | (.files // []) as $files
  | ([.SPDXID] + [($packages + $files)[].SPDXID]) as $ids
  | (if .spdxVersion != "SPDX-2.3" then "it isn'"'"'t SPDX 2.3 (spdxVersion)" else empty end),
    (if .dataLicense != "CC0-1.0" then "its data isn'"'"'t under CC0-1.0 (dataLicense)" else empty end),
    (if .documentNamespace | present | not then "it has no documentNamespace" else empty end),
    (if [.creationInfo.creators[]? | select(present)] == [] then "it names no creator" else empty end),
    (.creationInfo.created | select(type != "string" or (test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$") | not))
      | "its creationInfo.created, '"'"'\(.)'"'"', isn'"'"'t a UTC time (YYYY-MM-DDThh:mm:ssZ)"),
    (.creationInfo.creators[]? | select(present and (test("^(Tool|Person|Organization): \\S") | not))
      | "a creator, '"'"'\(.)'"'"', isn'"'"'t Tool:, Person: or Organization: and a name"),
    (if $packages == [] then "it lists no package" else empty end),
    ($packages[] | . as $package
      | ("versionInfo", "supplier", "downloadLocation", "licenseDeclared", "licenseConcluded")
      | select($package[.] | present | not) | "\($package.name // $package.SPDXID) has no \(.)"),
    ($packages[] | select((.supplier | present) and (.supplier | test("^((Person|Organization): \\S|NOASSERTION$)") | not))
      | "\(.name)'"'"'s supplier, '"'"'\(.supplier)'"'"', isn'"'"'t Person: or Organization: and a name, or NOASSERTION"),
    ($packages[] | . as $package | ("licenseDeclared", "licenseConcluded")
      | select(($package[.] | present) and ($package[.] | expression | not))
      | "\($package.name)'"'"'s \(.), '"'"'\($package[.])'"'"', isn'"'"'t an SPDX expression: identifiers joined by AND or OR, its parentheses balanced"),
    ($packages[] | .name as $name | .externalRefs[]? | select(.referenceType == "purl") | .referenceLocator
      | select(type != "string" or (test("^pkg:[a-z]+/[^@]+@[^@?#]+") | not))
      | "\($name)'"'"'s purl, \(.), isn'"'"'t pkg:<type>/<name>@<version>"),
    (($packages + $files)[] | (.name // .fileName) as $name | .checksums[]?
      | select((.algorithm == "SHA256" and (.checksumValue | test("^[0-9a-f]{64}$") | not))
        or (.algorithm == "SHA1" and (.checksumValue | test("^[0-9a-f]{40}$") | not)))
      | "\($name)'"'"'s \(.algorithm) checksum, \(.checksumValue), isn'"'"'t one"),
    ($files[] | select((.fileName | type == "string" and startswith("./")) | not)
      | "\(.SPDXID) has no fileName, its path in the app (./...)"),
    ($files[] | select(any(.checksums[]?; .algorithm == "SHA1") | not)
      | "\(.fileName // .SPDXID) has no SHA1 checksum, which SPDX asks of every file"),
    ($ids[] | select(type != "string" or (test("^SPDXRef-[A-Za-z0-9.-]+$") | not))
      | "\(tojson) isn'"'"'t an SPDXID: SPDXRef- and letters, digits, dots or hyphens"),
    ($ids | group_by(.)[] | select(length > 1) | "\(.[0]) is the SPDXID of \(length) elements"),
    ([.relationships[]? | select(.spdxElementId == "SPDXRef-PracticeKit"
        and (.relationshipType | IN("CONTAINS", "DEPENDS_ON"))) | .relatedSpdxElement] as $related
      | $packages[] | select(.SPDXID != "SPDXRef-PracticeKit" and (.SPDXID | IN($related[]) | not))
      | "\(.name // .SPDXID) isn'"'"'t a package PracticeKit CONTAINS or DEPENDS_ON"),
    ([.relationships[]? | select(.relationshipType == "GENERATES" and (.relatedSpdxElement | IN($files[].SPDXID)))
        | .spdxElementId] as $generating
      | $packages[] | select((.licenseDeclared | type == "string" and test("(^|[ (])LGPL-"))
        and (.SPDXID | IN($generating[]) | not))
      | "\(.name) is under the LGPL but GENERATES no file of the app'"'"'s: the binary of its framework, which make-sbom.sh finds in Contents/Frameworks, is missing"),
    ((.relationships[]? | .spdxElementId, .relatedSpdxElement), .documentDescribes[]?
      | select(IN($ids[]) | not) | "a relationship names \(.), which no element of the SBOM is"),
    (if $dmg == "" then empty
     else $packages[] | select(.SPDXID == "SPDXRef-PracticeKit")
       | select(any(.checksums[]?; .algorithm == "SHA256" and .checksumValue == $dmg) | not)
       | "PracticeKit'"'"'s checksum isn'"'"'t the disk image'"'"'s SHA-256, \($dmg)"
     end)'

sbom="$(cat)"
readonly sbom
if [[ -z "${sbom//[[:space:]]/}" ]]; then
  echo "check-sbom: the SBOM is empty" >&2
  exit 1
fi
# shellcheck disable=SC2310 # jq passes on jq's own status
if ! problems="$(jq -r --arg dmg "${dmg_sum}" "${program}" <<<"${sbom}")"; then
  echo "check-sbom: the SBOM isn't JSON jq can read" >&2
  exit 1
fi
if [[ -n "${problems}" ]]; then
  while IFS= read -r problem; do
    echo "check-sbom: ${problem}" >&2
  done <<<"${problems}"
  exit 1
fi
printf '%s\n' "${sbom}"
