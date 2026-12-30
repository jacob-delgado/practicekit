#!/usr/bin/env bash
#
# Tests for check-notice.sh, on small repositories made here: a package
# pinning one remote package, vendored code of two licenses, a model the
# app downloads, and a NOTICE that lists them, changed one way per case.
#
# Usage:
#   scripts/check-notice_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/check-notice.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

readonly revision=0123456789abcdef0123456789abcdef01234567
readonly other_revision=fedcba9876543210fedcba9876543210fedcba98

# notice writes a NOTICE listing what the repository ships, with the
# lines given after it.
#   notice <root> [line...]
notice() {
  local root="$1"
  shift
  printf '%s\n' "PracticeKit" "Copyright (c) 2026 Someone" "" \
    "- Widget 2.0.0 (acme/widget)" "  Copyright (c) Acme. MIT License." \
    "  In the app: Licenses/widget/LICENSE." \
    "  SPDX-License-Identifier: MIT" "  Supplier: Acme" "  Source: https://github.com/acme/widget" \
    "" "- Fast Math 1.0" "  Vendored in" "  Packages/Kit/ThirdParty/fastmath/." \
    "  In the app: Licenses/fastmath/LICENSE." \
    "  SPDX-License-Identifier: (BSD-3-Clause OR Zlib)" "  Supplier: Fast People" \
    "  Source: https://example.com/fastmath" \
    "" "- Thing 3.1" "  Vendored in Packages/Lib/ThirdParty/libthing/, built as Thing.framework." \
    "  In the app: Licenses/Thing/COPYING and Licenses/Thing/LGPL-2.1.txt." \
    "  SPDX-License-Identifier: LGPL-2.0-or-later AND LGPL-2.1-or-later" \
    "  Supplier: Thing Project" "  Source: https://thing.example.org" \
    "" "Models downloaded at run time:" "" "- Big Model (weights)" \
    "  At revision ${revision}." "  SPDX-License-Identifier: Apache-2.0" "  Supplier: Acme" \
    "  Source: https://huggingface.co/acme/big-model" "$@" >"${root}/NOTICE"
}

# model writes the app's model list, its source at the revision given.
#   model <root> <repository> <revision>
model() {
  mkdir -p "$1/Packages/Kit/Sources/Models"
  printf '%s\n' "public struct ModelAsset {" "    public init(name: String, source: String, files: [String]) {}" \
    "    public static let big = ModelAsset(" '        name: "big.aimodel",' \
    "        source: \"https://huggingface.co/$2/resolve/\"" \
    "            + \"$3/big.aimodel\"," "        files: [])" "}" \
    >"$1/Packages/Kit/Sources/Models/ModelAsset.swift"
}

# repo makes a repository that ships what NOTICE lists, and prints its
# root. Its files are left unstaged: the gate reads what git would commit.
#   repo <name>
repo() {
  local root="${workdir}/$1"
  mkdir -p "${root}/Packages/Kit/ThirdParty/fastmath" "${root}/Packages/Kit/ThirdParty/licenses/widget" \
    "${root}/Packages/Lib/ThirdParty/libthing" "${root}/Packages/Lib/Sources/Lib"
  git -C "${root}" init -q
  printf '%s\n' '.package(url: "https://github.com/acme/widget.git", exact: "2.0.0"),' \
    >"${root}/Packages/Kit/Package.swift"
  printf '%s\n' '{' '  "pins" : [' '    {' '      "identity" : "widget",' \
    '      "location" : "https://github.com/acme/widget.git",' \
    '      "state" : { "revision" : "abc", "version" : "2.0.0" }' '    }' '  ],' '  "version" : 3' '}' \
    >"${root}/Packages/Kit/Package.resolved"
  echo "int fast(void);" >"${root}/Packages/Kit/ThirdParty/fastmath/fast.h"
  echo "# Third-party code" >"${root}/Packages/Kit/ThirdParty/README.md"
  echo "MIT License" >"${root}/Packages/Kit/ThirdParty/licenses/widget/LICENSE"
  echo "int thing(void);" >"${root}/Packages/Lib/ThirdParty/libthing/thing.h"
  echo "// swift-tools-version: 6.2" >"${root}/Packages/Lib/Package.swift"
  echo "struct Lib {}" >"${root}/Packages/Lib/Sources/Lib/Lib.swift"
  model "${root}" acme/big-model "${revision}"
  notice "${root}"
  echo "${root}"
}

# edit changes a file with sed, as BSD and GNU sed both read it.
#   edit <file> <sed-expression>
edit() {
  sed -e "$2" "$1" >"$1.edited"
  mv "$1.edited" "$1"
}

# gate runs the gate on a repository.
#   gate <root>
gate() {
  NOTICE_ROOT="$1" "${script}"
}

shipped="$(repo shipped)"

unlisted_package="$(repo unlisted-package)"
edit "${unlisted_package}/NOTICE" '/^- Widget/,/^$/d'
other_version="$(repo other-version)"
edit "${other_version}/NOTICE" 's/^- Widget 2.0.0/- Widget 1.9.0/'
unpinned="$(repo unpinned)"
mkdir -p "${unpinned}/Packages/Other"
echo '.package(url: "https://github.com/acme/gadget.git", exact: "1.0.0"),' \
  >"${unpinned}/Packages/Other/Package.swift"
wrapped_unpinned="$(repo wrapped-unpinned)"
mkdir -p "${wrapped_unpinned}/Packages/Other"
printf '%s\n' '.package(' '    url: "https://github.com/acme/gadget.git",' '    exact: "1.0.0"),' \
  >"${wrapped_unpinned}/Packages/Other/Package.swift"
loose_file="$(repo loose-file)"
echo "int stb(void);" >"${loose_file}/Packages/Kit/ThirdParty/stb_image.h"
new_vendored="$(repo new-vendored)"
mkdir -p "${new_vendored}/Packages/Kit/ThirdParty/newcode/src"
echo "int new(void);" >"${new_vendored}/Packages/Kit/ThirdParty/newcode/src/new.h"
ignored_vendored="$(repo ignored-vendored)"
mkdir -p "${ignored_vendored}/Packages/Kit/ThirdParty/build"
echo "build/" >"${ignored_vendored}/Packages/Kit/ThirdParty/.gitignore"
echo "scratch" >"${ignored_vendored}/Packages/Kit/ThirdParty/build/out.o"
new_revision="$(repo new-revision)"
model "${new_revision}" acme/big-model "${other_revision}"
new_model="$(repo new-model)"
model "${new_model}" acme/bigger-model "${revision}"
not_allowed="$(repo not-allowed)"
edit "${not_allowed}/NOTICE" '/^- Widget/,/^$/s/Identifier: MIT/Identifier: GPL-3.0-only/'
# expression makes a repository whose Widget is under the expression
# given, and prints its root.
#   expression <name> <expression>
expression() {
  local root
  root="$(repo "$1")"
  edit "${root}/NOTICE" "/^- Widget/,/^\$/s/Identifier: MIT/Identifier: $2/"
  echo "${root}"
}
expression trailing-and 'MIT AND' >/dev/null
expression no-operator 'MIT BSD-2-Clause Zlib AND' >/dev/null
expression open-parenthesis '(MIT OR Zlib' >/dev/null
expression leading-or 'OR MIT' >/dev/null
expression star 'MIT AND *' >/dev/null
nested="$(expression nested '((MIT OR Zlib) AND BSD-3-Clause)')"
no_version="$(repo no-version)"
edit "${no_version}/NOTICE" 's/^- Fast Math 1.0/- Fast Math (fast people)/'
lgpl_other_framework="$(repo lgpl-other-framework)"
edit "${lgpl_other_framework}/NOTICE" 's/built as Thing.framework/built into LAME.framework/'
lgpl_inside="$(repo lgpl-inside)"
edit "${lgpl_inside}/NOTICE" 's/, built as Thing.framework\././'
no_license="$(repo no-license)"
edit "${no_license}/NOTICE" '/^- Widget/,/^$/{/SPDX-License-Identifier/d;}'
no_supplier="$(repo no-supplier)"
edit "${no_supplier}/NOTICE" '/^- Fast Math/,/^$/{/Supplier:/d;}'
no_license_text="$(repo no-license-text)"
edit "${no_license_text}/NOTICE" '/^- Fast Math/,/^$/{/In the app:/d;}'
no_source="$(repo no-source)"
# shellcheck disable=SC2016 # sed's $, the last line, not bash's
edit "${no_source}/NOTICE" '/^- Big Model/,${/Source:/d;}'
old_resolved="$(repo old-resolved)"
printf '%s\n' '{' '  "object" : { "pins" : [ { "package" : "evil",' \
  '    "repositoryURL" : "https://github.com/evil/evil.git",' \
  '    "state" : { "revision" : "abc", "version" : "6.6.6" } } ] },' '  "version" : 1' '}' \
  >"${old_resolved}/Packages/Kit/Package.resolved"
moving_model="$(repo moving-model)"
model "${moving_model}" acme/big-model main
registry_pin="$(repo registry-pin)"
printf '%s\n' '.package(url: "https://github.com/acme/widget.git", exact: "2.0.0"),' \
  '.package(id: "acme.gadget", exact: "1.0.0"),' >"${registry_pin}/Packages/Kit/Package.swift"
printf '%s\n' '{' '  "pins" : [' '    {' '      "identity" : "widget",' \
  '      "location" : "https://github.com/acme/widget.git",' \
  '      "state" : { "revision" : "abc", "version" : "2.0.0" }' '    },' \
  '    { "identity" : "acme.gadget", "kind" : "registry", "location" : "",' \
  '      "state" : { "version" : "1.0.0" } }' '  ],' '  "version" : 3' '}' \
  >"${registry_pin}/Packages/Kit/Package.resolved"
no_location="$(repo no-location)"
edit "${no_location}/Packages/Kit/Package.resolved" '/"location"/d'
registry_package="$(repo registry-package)"
printf '%s\n' '.package(url: "https://github.com/acme/widget.git", exact: "2.0.0"),' '.package(' \
  '    id: "acme.gadget", exact: "1.0.0"),' >"${registry_package}/Packages/Kit/Package.swift"
# binary_target writes Kit's manifest, a real one, its targets those
# given, beside a name and an address made at run time.
#   binary_target <root> <target>...
binary_target() {
  local root="$1"
  shift
  printf '%s\n' '// swift-tools-version: 6.2' 'import PackageDescription' \
    'let base = "https://example.com"' 'let package = Package(' '    name: "Kit",' \
    '    dependencies: [.package(url: "https://github.com/acme/widget.git", exact: "2.0.0")],' \
    '    targets: [' "$@" '    ])' >"${root}/Packages/Kit/Package.swift"
}
binary_target "$(repo unlisted-binary)" \
  '.binaryTarget(name: "Closed", url: "https://example.com/Closed.xcframework.zip", checksum: "a"),'
binary_target "$(repo listed-binary)" \
  '.binaryTarget(name: "Closed",' \
  '    url: "https://github.com/acme/widget/releases/download/2.0.0/Closed.zip", checksum: "a"),'
binary_target "$(repo made-binary)" \
  '.binaryTarget(name: String("Clo" + "sed"), url: base + "/Closed.xcframework.zip", checksum: "a"),'
binary_target "$(repo parenthesis-binary)" \
  '.binaryTarget(name: String("Closed"), url: "https://example.com/Closed.xcframework.zip", checksum: "a"),'
binary_target "$(repo climbing-binary)" \
  '.binaryTarget(name: "Closed",' \
  '    url: "https://github.com/acme/widget/../../evil/Closed.zip", checksum: "a"),'
binary_target "$(repo encoded-binary)" \
  '.binaryTarget(name: "Closed",' \
  '    url: "https://github.com/acme/widget/%2E%2e/evil/Closed.zip", checksum: "a"),'
binary_target "$(repo local-binary)" '.binaryTarget(name: "Local", path: "Frameworks/Local.xcframework"),'
unreadable_binary="$(repo unreadable-binary)"
printf '%s\n' '.binaryTarget(name: "Closed", url: "https://example.com/Closed.zip"' \
  >"${unreadable_binary}/Packages/Kit/Package.swift"
typed_model="$(repo typed-model)"
printf '%s\n' "extension ModelAsset {" "    static let other: ModelAsset = .init(" \
  '        name: "other.aimodel",' "        source: \"https://huggingface.co/acme/other-model/resolve/\"" \
  "            + \"${revision}/other.aimodel\"," "        files: [])" "}" \
  >"${typed_model}/Packages/Kit/Sources/Models/Other.swift"
built_source="$(repo built-source)"
printf '%s\n' "extension ModelAsset {" "    static let built = ModelAsset(" \
  '        name: "built.aimodel",' "        source: \"https://huggingface.co/\\(owner)/resolve/\"" \
  "            + \"${revision}/built.aimodel\"," "        files: [])" "}" \
  >"${built_source}/Packages/Kit/Sources/Models/Built.swift"
no_model="$(repo no-model)"
rm "${no_model}/Packages/Kit/Sources/Models/ModelAsset.swift"
nothing_listed="$(repo nothing-listed)"
echo "PracticeKit ships nothing of anyone else's." >"${nothing_listed}/NOTICE"
nothing_shipped="${workdir}/nothing-shipped"
mkdir -p "${nothing_shipped}"
git -C "${nothing_shipped}" init -q
notice "${nothing_shipped}"
no_notice="$(repo no-notice)"
rm "${no_notice}/NOTICE"

expect_output pass "a NOTICE that lists everything the app ships" "check-notice: NOTICE lists" \
  gate "${shipped}"
expect_output 2 "no NOTICE" "no NOTICE at" gate "${no_notice}"
expect_output fail "a pinned package the NOTICE doesn't list" \
  "Packages/Kit/Package.resolved pins https://github.com/acme/widget 2.0.0, which no NOTICE component's Source names" \
  gate "${unlisted_package}"
expect_output fail "a pinned package listed at another version" \
  "NOTICE lists Widget 1.9.0, but Packages/Kit/Package.resolved pins 2.0.0" gate "${other_version}"
expect_output fail "a package with a remote dependency and nothing pinning it" \
  "Packages/Other/Package.swift depends on a remote package, but no Package.resolved beside it pins one" \
  gate "${unpinned}"
expect_output fail "a remote dependency written over several lines, and nothing pinning it" \
  "Packages/Other/Package.swift depends on a remote package, but no Package.resolved beside it pins one" \
  gate "${wrapped_unpinned}"
expect_output fail "a file of code directly in a ThirdParty/" \
  "Packages/Kit/ThirdParty/stb_image.h is directly in ThirdParty/, where only README.md and license texts go" \
  gate "${loose_file}"
expect_output fail "vendored code the NOTICE doesn't name" \
  "Packages/Kit/ThirdParty/newcode is vendored code no NOTICE component names" gate "${new_vendored}"
expect_exit pass "a folder git ignores in a ThirdParty/" gate "${ignored_vendored}"
expect_output fail "a model at a revision the NOTICE doesn't name" \
  "the app downloads https://huggingface.co/acme/big-model at ${other_revision}, which no NOTICE component's Source and revision name" \
  gate "${new_revision}"
expect_output fail "a model from a repository the NOTICE doesn't name" \
  "the app downloads https://huggingface.co/acme/bigger-model at ${revision}" gate "${new_model}"
expect_output fail "a model at no pinned revision" \
  "the app downloads https://huggingface.co/acme/big-model at no pinned revision: pin it" \
  gate "${moving_model}"
expect_output fail "a registry package's pin, which has no location" \
  "acme.gadget is pinned with no location" gate "${registry_pin}"
expect_output fail "a pin without its location" "widget is pinned with no location" \
  gate "${no_location}"
expect_output fail "a registry package in a manifest" \
  "Packages/Kit/Package.swift depends on a package from a registry (.package(id:))" \
  gate "${registry_package}"
readonly unlisted="downloads the binary target Closed from https://example.com/Closed.xcframework.zip, which no NOTICE component's Source gives"
expect_output fail "a binary target downloaded from where no NOTICE Source is" \
  "Packages/Kit/Package.swift ${unlisted}" gate "${workdir}/unlisted-binary"
expect_exit pass "a binary target downloaded from under a NOTICE Source" gate "${workdir}/listed-binary"
expect_output fail "a binary target whose name and address are made at run time" \
  "Packages/Kit/Package.swift ${unlisted}" gate "${workdir}/made-binary"
expect_output fail "a binary target with a parenthesis before its address" \
  "Packages/Kit/Package.swift ${unlisted}" gate "${workdir}/parenthesis-binary"
expect_output fail "a binary target whose address climbs out of a NOTICE Source" \
  "Packages/Kit/Package.swift downloads the binary target Closed from https://github.com/acme/widget/../../evil/Closed.zip, an address with a dot segment" \
  gate "${workdir}/climbing-binary"
expect_output fail "a binary target whose address hides a dot segment" \
  "an address with a dot segment, a percent-encoded dot or slash, or a backslash" \
  gate "${workdir}/encoded-binary"
expect_output fail "a binary target in the repository the NOTICE doesn't name" \
  "Packages/Kit/Package.swift has the binary target Local at Packages/Kit/Frameworks/Local.xcframework, which no NOTICE component names" \
  gate "${workdir}/local-binary"
expect_output fail "a manifest naming a binary target that SwiftPM can't read" \
  "Packages/Kit/Package.swift names binaryTarget, but SwiftPM can't evaluate it" \
  gate "${unreadable_binary}"
expect_output fail "a model declared with its type, '.init(', from a repository the NOTICE doesn't name" \
  "the app downloads https://huggingface.co/acme/other-model at ${revision}" gate "${typed_model}"
expect_output fail "a model whose source isn't string literals" \
  "Packages/Kit/Sources/Models/Built.swift makes a ModelAsset whose source isn't string literals joined by +" \
  gate "${built_source}"
expect_output fail "no model found, though the app downloads one" \
  "found no model the app downloads (a ModelAsset in the packages' sources)" gate "${no_model}"
expect_output fail "a license outside the allowed list" \
  "Widget is under GPL-3.0-only, which isn't an allowed license" gate "${not_allowed}"
for broken in trailing-and no-operator open-parenthesis leading-or star; do
  expect_output fail "a license that isn't an SPDX expression: ${broken}" \
    "isn't an SPDX expression: identifiers joined by AND or OR" gate "${workdir}/${broken}"
done
expect_exit pass "a license expression in nested parentheses" gate "${nested}"
expect_output fail "a component the app ships with no version" \
  "Fast Math gives no version ('- <name> <version>')" gate "${no_version}"
expect_output fail "the LGPL for a component that isn't a library of its own" \
  "Thing is under the LGPL but names no framework of its own (Thing.framework)" gate "${lgpl_inside}"
expect_output fail "the LGPL for a component that names another's framework" \
  "Thing is under the LGPL but names no framework of its own (Thing.framework)" \
  gate "${lgpl_other_framework}"
expect_output fail "a component without its license" \
  "Widget has no 'SPDX-License-Identifier:' line" gate "${no_license}"
expect_output fail "a component without its supplier" "Fast Math has no 'Supplier:' line" \
  gate "${no_supplier}"
expect_output fail "a component without its source" "Big Model has no 'Source:' line" \
  gate "${no_source}"
expect_output fail "a component the app ships without its license text in the app" \
  "Fast Math names no license text in the app" gate "${no_license_text}"
expect_output fail "a Package.resolved whose pins can't be read" \
  "Packages/Kit/Package.resolved has pins jq can't read" gate "${old_resolved}"
expect_output fail "a NOTICE that lists no component" "the NOTICE lists no component" \
  gate "${nothing_listed}"
expect_output fail "a repository with nothing to hold the NOTICE to" \
  "found no package, vendored code or model the app ships, so nothing was checked" \
  gate "${nothing_shipped}"

finish_tests
