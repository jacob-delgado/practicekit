#!/usr/bin/env bash
#
# Tests for make-sbom.sh, on a small app made here: its NOTICE lists a
# Swift package the repository pins, vendored code from GitHub, a library
# of its own embedded as a framework, and a model the app downloads.
#
# Usage:
#   scripts/release/make-sbom_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/make-sbom.sh"

# shellcheck source=../lib/testing.sh
source "${here}/../lib/testing.sh"

readonly revision=0123456789abcdef0123456789abcdef01234567
readonly pin=89abcdef0123456789abcdef0123456789abcdef
readonly fast_sum=1111111111111111111111111111111111111111111111111111111111111111
readonly thing_sum=2222222222222222222222222222222222222222222222222222222222222222
readonly root="${workdir}/repository"
readonly app="${workdir}/Test.app"
readonly dmg="${workdir}/Test-1.2.3.dmg"
readonly sbom="${workdir}/sbom.json"

mkdir -p "${root}/Packages/Kit/Sources/Models" "${root}/Packages/Kit/ThirdParty" "${app}/Contents/MacOS" \
  "${app}/Contents/Frameworks/Thing.framework/Versions/A" "${app}/Contents/Resources/Licenses"
git -C "${root}" init -q
printf '%s\n' '{' '  "pins" : [' '    {' '      "identity" : "widget",' \
  '      "location" : "https://github.com/acme/widget.git",' \
  "      \"state\" : { \"revision\" : \"${pin}\", \"version\" : \"2.0.0\" }" '    }' '  ],' '  "version" : 3' '}' \
  >"${root}/Packages/Kit/Package.resolved"
printf '%s\n' "# Third-party code" "" "| Component | Version | License | Source | Tarball SHA-256 |" \
  "| --- | --- | --- | --- | --- |" \
  "| Fast Math | 1.0 | BSD-3-Clause | [Fast-People/Fast-Math](https://github.com/Fast-People/Fast-Math/archive/refs/tags/1.0.tar.gz) | \`${fast_sum}\` |" \
  "| Thing | 3.1 | LGPL | [thing-3.1.tar.gz](https://downloads.example.org/thing/thing-3.1.tar.gz) | \`${thing_sum}\` |" \
  >"${root}/Packages/Kit/ThirdParty/README.md"
printf '%s\n' "public static let big = ModelAsset(" \
  "    source: \"https://huggingface.co/acme/big-model/resolve/\"" \
  "        + \"${revision}/big.aimodel\"," "    files: [])" \
  >"${root}/Packages/Kit/Sources/Models/ModelAsset.swift"
plutil -create xml1 "${app}/Contents/Info.plist"
plutil -insert CFBundleExecutable -string Test "${app}/Contents/Info.plist"
plutil -insert CFBundleShortVersionString -string 1.2.3 "${app}/Contents/Info.plist"
echo "the app" >"${app}/Contents/MacOS/Test"
echo "the thing library" >"${app}/Contents/Frameworks/Thing.framework/Versions/A/Thing"
ln -s A "${app}/Contents/Frameworks/Thing.framework/Versions/Current"
ln -s Versions/Current/Thing "${app}/Contents/Frameworks/Thing.framework/Thing"
echo "MIT License" >"${app}/Contents/Resources/Licenses/LICENSE"
printf '%s\n' "PracticeKit" "Copyright (c) 2026 Some One" "Licensed under the MIT License." "" \
  "- Widget 2.0.0 (acme/widget)" "  SPDX-License-Identifier: MIT" "  Supplier: Acme" \
  "  Source: https://github.com/acme/widget" "" \
  "- Fast Math 1.0" "  SPDX-License-Identifier: BSD-3-Clause" "  Supplier: Fast People" \
  "  Source: https://github.com/Fast-People/Fast-Math" "" \
  "- Thing 3.1 (thing.example.org)" "  Built as Thing.framework. PracticeKit's Thing is modified." \
  "  SPDX-License-Identifier: LGPL-2.0-or-later AND LGPL-2.1-or-later" "  Supplier: Thing Project" \
  "  Source: https://downloads.example.org/thing/thing-3.1.tar.gz" "" \
  "Models downloaded at run time:" "" "- Big Model (weights)" "  At revision ${revision}." \
  "  SPDX-License-Identifier: Apache-2.0" "  Supplier: Acme" \
  "  Source: https://huggingface.co/acme/big-model" \
  >"${app}/Contents/Resources/Licenses/NOTICE"
echo "a disk image" >"${dmg}"
git -C "${root}" -c user.name=Test -c user.email=test@example.com commit -q --allow-empty -m "A commit"
commit="$(git -C "${root}" rev-parse --short=12 HEAD)"
readonly commit

# sha256 prints a file's SHA-256.
#   sha256 <file>
sha256() {
  shasum -a 256 "$1" | cut -d' ' -f1
}

# make runs the script on the app, with the disk image when asked, into
# the SBOM file.
#   make [dmg]
make() {
  SBOM_ROOT="${root}" "${script}" "${app}" acme/kit "$@" >"${sbom}"
}

# holds passes when jq finds the expression true of the SBOM made last.
#   holds <jq-expression>
holds() {
  jq -e "$1" "${sbom}" >/dev/null
}

# package prints the jq path to the package named, for holds.
#   package <name>
package() {
  printf '(.packages[] | select(.name == "%s"))' "$1"
}

# related passes when the SBOM relates PracticeKit to the package named so.
#   related <relationship> <name>
related() {
  holds "$(package "$2").SPDXID as \$id | any(.relationships[]; .spdxElementId == \"SPDXRef-PracticeKit\" and .relationshipType == \"$1\" and .relatedSpdxElement == \$id)"
}

expect_exit pass "makes an SBOM of the app and its disk image" make "${dmg}"
expect_exit pass "an SPDX 2.3 document under CC0 that describes PracticeKit" holds \
  '.spdxVersion == "SPDX-2.3" and .dataLicense == "CC0-1.0" and .SPDXID == "SPDXRef-DOCUMENT"
    and .name == "PracticeKit-1.2.3" and .documentDescribes == ["SPDXRef-PracticeKit"]
    and (.creationInfo.created | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z$"))
    and (.creationInfo.creators | length > 0)
    and (.documentNamespace | startswith("https://github.com/acme/kit/"))'
expect_exit pass "made by this script at the commit it ran from, for the copyright holder" holds \
  ".creationInfo.creators == [\"Tool: practicekit-make-sbom-${commit}\", \"Person: Some One\"]"
expect_exit pass "PracticeKit's copyright, as the NOTICE gives it" holds \
  "$(package PracticeKit) | .copyrightText == \"Copyright (c) 2026 Some One\""
expect_exit pass "PracticeKit at its version, MIT, its supplier and the disk image's SHA-256" holds \
  "$(package PracticeKit) | .versionInfo == \"1.2.3\" and .licenseDeclared == \"MIT\"
    and .supplier == \"Person: Some One\"
    and .checksums == [{\"algorithm\": \"SHA256\", \"checksumValue\": \"$(sha256 "${dmg}")\"}]
    and .downloadLocation == \"https://github.com/acme/kit/releases/download/v1.2.3/PracticeKit-1.2.3.dmg\""
expect_exit pass "every component the NOTICE lists, and nothing else" holds \
  '[.packages[].name] | sort == ["Big Model", "Fast Math", "PracticeKit", "Thing", "Widget"]'
expect_exit pass "a Swift package pinned: its version, license, supplier and Swift purl" holds \
  "$(package Widget) | .versionInfo == \"2.0.0\" and .licenseConcluded == \"MIT\"
    and .supplier == \"Organization: Acme\" and .downloadLocation == \"https://github.com/acme/widget\"
    and .externalRefs == [{\"referenceCategory\": \"PACKAGE-MANAGER\", \"referenceType\": \"purl\",
      \"referenceLocator\": \"pkg:swift/github.com/acme/widget@2.0.0\"}]"
expect_exit pass "a Swift package the app contains" related CONTAINS Widget
expect_exit pass "a Swift package: the revision Package.resolved pins" holds \
  "$(package Widget) | (.sourceInfo | test(\"${pin}\")) and (has(\"checksums\") | not)"
expect_exit pass "vendored code from GitHub: a GitHub purl, lowercase" holds \
  "$(package "Fast Math") | .externalRefs[0].referenceLocator == \"pkg:github/fast-people/fast-math@1.0\""
expect_exit pass "vendored code: the tarball its README pins, and that tarball's SHA-256" holds \
  "$(package "Fast Math") | .downloadLocation == \"https://github.com/Fast-People/Fast-Math/archive/refs/tags/1.0.tar.gz\"
    and .checksums == [{\"algorithm\": \"SHA256\", \"checksumValue\": \"${fast_sum}\"}]"
expect_exit pass "a library of its own: its license, its tarball's SHA-256, and modified" holds \
  "$(package Thing) | .licenseDeclared == \"LGPL-2.0-or-later AND LGPL-2.1-or-later\"
    and .checksums == [{\"algorithm\": \"SHA256\", \"checksumValue\": \"${thing_sum}\"}]
    and (.sourceInfo | test(\"modified\"; \"i\"))"
expect_exit pass "the library's binary in the app: a file, its SHA-1 and SHA-256" holds \
  ".files == [{\"SPDXID\": \"SPDXRef-File-Thing\",
    \"fileName\": \"./Contents/Frameworks/Thing.framework/Versions/A/Thing\",
    \"checksums\": [{\"algorithm\": \"SHA1\", \"checksumValue\": \"$(shasum -a 1 "${app}/Contents/Frameworks/Thing.framework/Versions/A/Thing" | cut -d' ' -f1)\"},
      {\"algorithm\": \"SHA256\", \"checksumValue\": \"$(sha256 "${app}/Contents/Frameworks/Thing.framework/Versions/A/Thing")\"}],
    \"licenseConcluded\": \"LGPL-2.0-or-later AND LGPL-2.1-or-later\", \"copyrightText\": \"NOASSERTION\"}]"
expect_exit pass "the library generates the file, and the app contains it" holds \
  'any(.relationships[]; .spdxElementId == "SPDXRef-Package-Thing" and .relationshipType == "GENERATES"
      and .relatedSpdxElement == "SPDXRef-File-Thing")
    and any(.relationships[]; .spdxElementId == "SPDXRef-PracticeKit" and .relationshipType == "CONTAINS"
      and .relatedSpdxElement == "SPDXRef-File-Thing")'
expect_exit pass "a source elsewhere: a generic purl with where it downloads from" holds \
  "$(package Thing) | .externalRefs[0].referenceLocator
    == \"pkg:generic/thing@3.1?download_url=https%3A%2F%2Fdownloads.example.org%2Fthing%2Fthing-3.1.tar.gz\""
expect_exit pass "the model: at its revision, downloaded at run time" holds \
  "$(package "Big Model") | .versionInfo == \"${revision}\"
    and .externalRefs[0].referenceLocator == \"pkg:huggingface/acme/big-model@${revision}\"
    and (.comment | test(\"downloaded at run time\"))"
expect_exit pass "the model is a dependency, not contained" related DEPENDS_ON "Big Model"
expect_exit fail "the model isn't contained" related CONTAINS "Big Model"
# shellcheck disable=SC2016 # jq's $ids, not bash's
expect_exit pass "every relationship names packages the SBOM holds" holds \
  '[(.packages + .files)[].SPDXID] as $ids | all(.relationships[];
    (.spdxElementId | IN($ids[], "SPDXRef-DOCUMENT")) and (.relatedSpdxElement | IN($ids[])))'

expect_exit pass "makes an SBOM of the app alone" make
expect_exit pass "without the disk image, PracticeKit has no checksum" holds \
  "$(package PracticeKit) | has(\"checksums\") | not"

# A jq first on PATH that fails, so a call that doesn't go through JQ
# fails the case.
real_jq="$(command -v jq)"
readonly real_jq broken_jq="${workdir}/broken-jq"
mkdir -p "${broken_jq}"
printf '%s\n' '#!/bin/sh' 'echo "the jq on PATH ran" >&2' 'exit 3' >"${broken_jq}/jq"
chmod +x "${broken_jq}/jq"
expect_exit pass "makes an SBOM with the jq JQ names, and no other" \
  env JQ="${real_jq}" PATH="${broken_jq}:${PATH}" SBOM_ROOT="${root}" "${script}" "${app}" acme/kit "${dmg}"
expect_exit fail "fails when the jq JQ names isn't there" \
  env JQ="${workdir}/no-jq" SBOM_ROOT="${root}" "${script}" "${app}" acme/kit

no_commit="${workdir}/no-commit"
cp -R "${root}" "${no_commit}"
rm -rf "${no_commit}/.git"
git -C "${no_commit}" init -q
expect_output fail "a repository with no commit to name the tool's version by" \
  "make-sbom: ${no_commit} has no commit to name this script's version by" \
  env SBOM_ROOT="${no_commit}" "${script}" "${app}" acme/kit

old_resolved="${workdir}/old-resolved"
cp -R "${root}" "${old_resolved}"
printf '%s\n' '{ "object" : { "pins" : [] }, "version" : 1 }' >"${old_resolved}/Packages/Kit/Package.resolved"
expect_output fail "a Package.resolved whose pins can't be read" \
  "make-sbom: Packages/Kit/Package.resolved has pins jq can't read" \
  env SBOM_ROOT="${old_resolved}" "${script}" "${app}" acme/kit

# listing makes a copy of the app whose NOTICE goes on with the lines
# given, and prints its path.
#   listing <name> <line>...
listing() {
  local copy="${workdir}/$1"
  shift
  cp -R "${app}" "${copy}"
  printf '%s\n' "" "$@" >>"${copy}/Contents/Resources/Licenses/NOTICE"
  echo "${copy}"
}
no_version="$(listing no-version "- Loose Code (somewhere)" "  SPDX-License-Identifier: MIT" \
  "  Supplier: Someone" "  Source: https://example.com/loose")"
expect_output fail "a component with no version" "check-sbom: Loose Code has no versionInfo" \
  env SBOM_ROOT="${root}" "${script}" "${no_version}" acme/kit
same_id="$(listing same-id "- Fast-Math 2.0" "  SPDX-License-Identifier: MIT" \
  "  Supplier: Someone" "  Source: https://example.com/fast-math")"
expect_output fail "two components named alike" \
  "check-sbom: SPDXRef-Package-Fast-Math is the SPDXID of 2 elements" \
  env SBOM_ROOT="${root}" "${script}" "${same_id}" acme/kit

no_notice="${workdir}/no-notice"
cp -R "${app}" "${no_notice}"
rm "${no_notice}/Contents/Resources/Licenses/NOTICE"
expect_output 2 "an app without its NOTICE" "no NOTICE in" \
  env SBOM_ROOT="${root}" "${script}" "${no_notice}" acme/kit
not_mit="${workdir}/not-mit"
cp -R "${app}" "${not_mit}"
echo "Apache License" >"${not_mit}/Contents/Resources/Licenses/LICENSE"
expect_output fail "an app whose own license isn't MIT" \
  "Contents/Resources/Licenses/LICENSE isn't the MIT License" \
  env SBOM_ROOT="${root}" "${script}" "${not_mit}" acme/kit
expect_output 2 "no repository given" "Usage:" "${script}" "${app}"

finish_tests
