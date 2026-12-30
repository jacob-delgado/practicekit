#!/usr/bin/env bash
#
# Tests for check-sbom.sh, on a small SBOM written here as make-sbom.sh
# writes one, then broken one way per case.
#
# Usage:
#   scripts/release/check-sbom_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/check-sbom.sh"

# shellcheck source=../lib/testing.sh
source "${here}/../lib/testing.sh"

readonly dmg="${workdir}/Test-1.2.3.dmg"
readonly good="${workdir}/good.json"
echo "a disk image" >"${dmg}"
dmg_sum="$(shasum -a 256 "${dmg}" | cut -d' ' -f1)"
readonly dmg_sum
readonly binary_sum=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef

jq -n --arg dmg "${dmg_sum}" --arg binary "${binary_sum}" '
  def package($id; $name; $version; $license; $purl):
    {SPDXID: $id, name: $name, versionInfo: $version, supplier: "Organization: Acme",
      downloadLocation: "https://example.com/\($name)", filesAnalyzed: false,
      licenseConcluded: $license, licenseDeclared: $license, copyrightText: "NOASSERTION",
      externalRefs: [{referenceCategory: "PACKAGE-MANAGER", referenceType: "purl", referenceLocator: $purl}]};
  {
    spdxVersion: "SPDX-2.3", dataLicense: "CC0-1.0", SPDXID: "SPDXRef-DOCUMENT", name: "Test-1.2.3",
    documentNamespace: "https://example.com/sbom/Test-1.2.3", documentDescribes: ["SPDXRef-PracticeKit"],
    creationInfo: {created: "2026-12-30T00:00:00Z", creators: ["Tool: test"]},
    packages: [
      (package("SPDXRef-PracticeKit"; "PracticeKit"; "1.2.3"; "MIT"; "pkg:github/acme/kit@v1.2.3")
        + {checksums: [{algorithm: "SHA256", checksumValue: $dmg}]}),
      package("SPDXRef-Package-Widget"; "Widget"; "2.0.0"; "(MIT OR Zlib) AND BSD-2-Clause";
        "pkg:swift/github.com/acme/widget@2.0.0")
    ],
    files: [{SPDXID: "SPDXRef-File-Widget", fileName: "./Contents/Frameworks/Widget.framework/Widget",
      checksums: [{algorithm: "SHA1", checksumValue: "0123456789abcdef0123456789abcdef01234567"},
        {algorithm: "SHA256", checksumValue: $binary}]}],
    relationships: [
      {spdxElementId: "SPDXRef-DOCUMENT", relationshipType: "DESCRIBES", relatedSpdxElement: "SPDXRef-PracticeKit"},
      {spdxElementId: "SPDXRef-PracticeKit", relationshipType: "CONTAINS", relatedSpdxElement: "SPDXRef-Package-Widget"},
      {spdxElementId: "SPDXRef-Package-Widget", relationshipType: "GENERATES", relatedSpdxElement: "SPDXRef-File-Widget"}
    ]
  }' >"${good}"

# broken writes the good SBOM changed by the jq expression given, as the
# case's name, and prints its path.
#   broken <name> <jq-expression>
broken() {
  jq "$2" "${good}" >"${workdir}/$1.json"
  echo "${workdir}/$1.json"
}

# check runs the script on an SBOM file, with the disk image when given.
#   check <sbom> [dmg]
check() {
  local sbom="$1"
  shift
  "${script}" "$@" <"${sbom}"
}

# widget is the jq path to the Widget package.
readonly widget='.packages[1]'

expect_exit pass "an SBOM that holds, with its disk image" check "${good}" "${dmg}"
expect_output pass "prints the SBOM unchanged" '"name": "Test-1.2.3"' check "${good}"
expect_output fail "not SPDX 2.3" "it isn't SPDX 2.3" check "$(broken old '.spdxVersion = "SPDX-2.2"')"
expect_output fail "no creator" "it names no creator" check "$(broken no-creator '.creationInfo.creators = []')"
expect_output fail "an empty version" "Widget has no versionInfo" \
  check "$(broken no-version "${widget}.versionInfo = \"\"")"
expect_output fail "no download location" "Widget has no downloadLocation" \
  check "$(broken no-download "del(${widget}.downloadLocation)")"
expect_output fail "no supplier" "Widget has no supplier" check "$(broken no-supplier "${widget}.supplier = null")"
expect_output fail "a supplier with no name, as an empty NOTICE line makes it" \
  "Widget's supplier, 'Organization: ', isn't Person: or Organization: and a name, or NOASSERTION" \
  check "$(broken nameless-supplier "${widget}.supplier = \"Organization: \"")"
expect_output fail "an empty SPDXID" '"" isn'"'"'t an SPDXID' \
  check "$(broken empty-id "${widget}.SPDXID = \"\" | .relationships[1].relatedSpdxElement = \"\"")"
expect_output fail "no time it was made" "its creationInfo.created, '', isn't a UTC time" \
  check "$(broken no-created '.creationInfo.created = ""')"
expect_output fail "a creator with no name" "a creator, 'Tool: ', isn't Tool:, Person: or Organization: and a name" \
  check "$(broken nameless-creator '.creationInfo.creators = ["Tool: "]')"
expect_output fail "a package PracticeKit neither contains nor depends on" \
  "Widget isn't a package PracticeKit CONTAINS or DEPENDS_ON" check "$(broken unrelated 'del(.relationships[1])')"
expect_output fail "no license" "Widget has no licenseDeclared" \
  check "$(broken no-license "${widget}.licenseDeclared = \"\"")"
for expression in 'MIT AND' 'MIT BSD-2-Clause' '(MIT OR Zlib' 'OR MIT' 'MIT AND *' ')MIT('; do
  expect_output fail "a license that isn't an SPDX expression: ${expression}" \
    "Widget's licenseConcluded, '${expression}', isn't an SPDX expression" \
    check "$(broken "license-${cases}" "${widget}.licenseConcluded = \"${expression}\"")"
done
expect_output fail "a purl without a version" "Widget's purl, pkg:swift/github.com/acme/widget@, isn't" \
  check "$(broken no-purl-version "${widget}.externalRefs[0].referenceLocator = \"pkg:swift/github.com/acme/widget@\"")"
expect_output fail "a SHA-256 that isn't one" "Widget's SHA256 checksum, abc, isn't" \
  check "$(broken short-sum '.packages[1].checksums = [{algorithm: "SHA256", checksumValue: "abc"}]')"
expect_output fail "a file's SHA-1 that isn't one" "./Contents/Frameworks/Widget.framework/Widget's SHA1 checksum" \
  check "$(broken short-file-sum '.files[0].checksums[0].checksumValue = "0123"')"
expect_output fail "a file without its SHA-1" \
  "./Contents/Frameworks/Widget.framework/Widget has no SHA1 checksum" \
  check "$(broken no-file-sha1 'del(.files[0].checksums[0])')"
expect_output fail "a file without its path in the app" "SPDXRef-File-Widget has no fileName" \
  check "$(broken no-file-name '.files[0].fileName = "Widget"')"
expect_output fail "two packages with one SPDXID" "SPDXRef-Package-Widget is the SPDXID of 2 elements" \
  check "$(broken same-id '.packages += [.packages[1] | .name = "Widget Two"]')"
expect_output fail "a relationship to an element the SBOM doesn't hold" \
  "a relationship names SPDXRef-Package-Gone, which no element of the SBOM is" \
  check "$(broken dangling '.relationships[1].relatedSpdxElement = "SPDXRef-Package-Gone"')"
expect_output fail "a disk image whose SHA-256 PracticeKit doesn't carry" \
  "PracticeKit's checksum isn't the disk image's SHA-256" \
  check "$(broken no-dmg-sum 'del(.packages[0].checksums)')" "${dmg}"
expect_output fail "not JSON" "isn't JSON jq can read" check "${dmg}"
: >"${workdir}/empty.json"
expect_output fail "nothing at all" "the SBOM is empty" check "${workdir}/empty.json"
readonly lgpl="${widget}.licenseDeclared = \"LGPL-2.1-or-later\" | ${widget}.licenseConcluded = \"LGPL-2.1-or-later\""
expect_exit pass "an LGPL package that generates the framework the app ships" check "$(broken lgpl "${lgpl}")"
expect_output fail "an LGPL package with no file of its framework" \
  "Widget is under the LGPL but GENERATES no file of the app's" \
  check "$(broken lgpl-no-file "${lgpl} | del(.relationships[2])")"
expect_output 2 "a disk image that isn't there" "no disk image at" check "${good}" "${workdir}/none.dmg"

finish_tests
