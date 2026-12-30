#!/usr/bin/env bash
#
# Tests for check-notice.sh, on small repositories made here: a package
# pinning one remote package, vendored code of two licenses, and a NOTICE
# that lists them and a model the app downloads, changed one way per case.
# That NOTICE lists every model the app's code downloads, and no other, is
# SeparationTests' ModelNoticeTests' to check.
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

# manifest writes a manifest SwiftPM evaluates, its dependencies and
# targets those given, as written in a Package(...), beside a name and
# an address made at run time.
#   manifest <file> <dependencies> [target...]
manifest() {
  local file="$1" dependencies="$2"
  shift 2
  printf '%s\n' '// swift-tools-version: 6.2' 'import PackageDescription' \
    'let base = "https://example.com"' 'let package = Package(' '    name: "Kit",' \
    "    dependencies: [${dependencies}]," '    targets: [' "$@" '    ])' >"${file}"
}
readonly widget='.package(url: "https://github.com/acme/widget.git", exact: "2.0.0")'
readonly gadget='.package(url: "https://github.com/acme/gadget.git", exact: "1.0.0")'

# project writes the app's Xcode project, as Xcode writes it (JSON with
# trailing commas), its packages list the entries given.
#   project <root> <entry>...
project() {
  local root="$1"
  shift
  mkdir -p "${root}/App.xcodeproj"
  printf '%s\n' '{' '  "default-configuration": "Debug",' '  "packages": [' "$@" '  ],' '}' \
    >"${root}/App.xcodeproj/project.xcproj"
}
readonly local_kit='    { "kind": "local", "path": "Packages/Kit", },'

# repo makes a repository that ships what NOTICE lists, and prints its
# root. Its files are left unstaged: the gate reads what git would commit.
#   repo <name>
repo() {
  local root="${workdir}/$1"
  mkdir -p "${root}/Packages/Kit/ThirdParty/fastmath" "${root}/Packages/Kit/ThirdParty/licenses/widget" \
    "${root}/Packages/Lib/ThirdParty/libthing" "${root}/Packages/Lib/Sources/Lib"
  git -C "${root}" init -q
  manifest "${root}/Packages/Kit/Package.swift" "${widget}"
  project "${root}" "${local_kit}"
  printf '%s\n' '{' '  "pins" : [' '    {' '      "identity" : "widget",' \
    '      "location" : "https://github.com/acme/widget.git",' \
    '      "state" : { "revision" : "abc", "version" : "2.0.0" }' '    }' '  ],' '  "version" : 3' '}' \
    >"${root}/Packages/Kit/Package.resolved"
  echo "int fast(void);" >"${root}/Packages/Kit/ThirdParty/fastmath/fast.h"
  echo "# Third-party code" >"${root}/Packages/Kit/ThirdParty/README.md"
  echo "MIT License" >"${root}/Packages/Kit/ThirdParty/licenses/widget/LICENSE"
  echo "int thing(void);" >"${root}/Packages/Lib/ThirdParty/libthing/thing.h"
  echo "struct Lib {}" >"${root}/Packages/Lib/Sources/Lib/Lib.swift"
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
manifest "${unpinned}/Packages/Other/Package.swift" "${gadget}"
unpinned_beside="$(repo unpinned-beside)"
manifest "${unpinned_beside}/Packages/Kit/Package.swift" "${widget}, ${gadget}"
local_git="$(repo local-git)"
manifest "${local_git}/Packages/Kit/Package.swift" "${widget}, .package(url: \"/tmp/kit-local.git\", branch: \"main\")"
loose_file="$(repo loose-file)"
echo "int stb(void);" >"${loose_file}/Packages/Kit/ThirdParty/stb_image.h"
new_vendored="$(repo new-vendored)"
mkdir -p "${new_vendored}/Packages/Kit/ThirdParty/newcode/src"
echo "int new(void);" >"${new_vendored}/Packages/Kit/ThirdParty/newcode/src/new.h"
ignored_vendored="$(repo ignored-vendored)"
mkdir -p "${ignored_vendored}/Packages/Kit/ThirdParty/build"
echo "build/" >"${ignored_vendored}/Packages/Kit/ThirdParty/.gitignore"
echo "scratch" >"${ignored_vendored}/Packages/Kit/ThirdParty/build/out.o"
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
# The reader's own separator in a supplier, which would make what follows
# it the component's source.
forged_source="$(repo forged-source)"
edit "${forged_source}/NOTICE" "s|  Supplier: Acme|  Supplier: Acme"$'\037'"https://example.com/elsewhere|"
no_source="$(repo no-source)"
# shellcheck disable=SC2016 # sed's $, the last line, not bash's
edit "${no_source}/NOTICE" '/^- Big Model/,${/Source:/d;}'
decoy_pins="$(repo decoy-pins)"
printf '%s\n' '{' '  "pins" : [],' '  "object" : { "pins" : [ { "package" : "evil",' \
  '    "repositoryURL" : "https://github.com/evil/evil.git",' \
  '    "state" : { "revision" : "abc", "version" : "6.6.6" } } ] },' '  "version" : 1' '}' \
  >"${decoy_pins}/Packages/Kit/Package.resolved"
old_resolved="$(repo old-resolved)"
printf '%s\n' '{' '  "object" : { "pins" : [ { "package" : "evil",' \
  '    "repositoryURL" : "https://github.com/evil/evil.git",' \
  '    "state" : { "revision" : "abc", "version" : "6.6.6" } } ] },' '  "version" : 1' '}' \
  >"${old_resolved}/Packages/Kit/Package.resolved"
registry_pin="$(repo registry-pin)"
manifest "${registry_pin}/Packages/Kit/Package.swift" "${widget}, .package(id: \"acme.gadget\", exact: \"1.0.0\")"
printf '%s\n' '{' '  "pins" : [' '    {' '      "identity" : "widget",' \
  '      "location" : "https://github.com/acme/widget.git",' \
  '      "state" : { "revision" : "abc", "version" : "2.0.0" }' '    },' \
  '    { "identity" : "acme.gadget", "kind" : "registry", "location" : "",' \
  '      "state" : { "version" : "1.0.0" } }' '  ],' '  "version" : 3' '}' \
  >"${registry_pin}/Packages/Kit/Package.resolved"
forged_pin="$(repo forged-pin)"
edit "${forged_pin}/Packages/Kit/Package.resolved" \
  's#"location" : "https://github.com/acme/widget.git"#"location" : "https://github.com/acme/widget.git\\n\\u001fhttps://github.com/evil/evil.git"#'
no_location="$(repo no-location)"
edit "${no_location}/Packages/Kit/Package.resolved" '/"location"/d'
registry_package="$(repo registry-package)"
manifest "${registry_package}/Packages/Kit/Package.swift" "${widget}, .package(
    id: \"acme.gadget\", exact: \"1.0.0\")"
# binary_target writes Kit's manifest, its targets those given.
#   binary_target <root> <target>...
binary_target() {
  manifest "$1/Packages/Kit/Package.swift" "${widget}" "${@:2}"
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
versioned_binary="$(repo versioned-binary)"
manifest "${versioned_binary}/Packages/Kit/Package@swift-6.swift" "${widget}" \
  '.binaryTarget(name: "Closed", url: "https://example.com/Closed.xcframework.zip", checksum: "a"),'
versioned_dependency="$(repo versioned-dependency)"
manifest "${versioned_dependency}/Packages/Kit/Package@swift-6.swift" "${widget}, ${gadget}"
binary_target "$(repo tab-binary)" '.binaryTarget(name: "Closed",' \
  '    url: "https://github.com/acme/widget/.\t./evil/Closed.zip", checksum: "a"),'
binary_target "$(repo backslash-binary)" '.binaryTarget(name: "Closed",' \
  '    url: "https://github.com/acme/widget/..\\evil/Closed.zip", checksum: "a"),'
binary_target "$(repo accented-binary)" '.binaryTarget(name: "Closed",' \
  '    url: "https://github.com/acme/widget/é/Closed.zip", checksum: "a"),'
binary_target "$(repo forged-binary)" '.binaryTarget(name: "Closed",' \
  '    url: "https://github.com/acme/widget/Closed.zip\n\u{1F}https://example.com/Evil.zip", checksum: "a"),'
binary_target "$(repo nameless-binary)" \
  '.binaryTarget(name: "", url: "https://github.com/acme/widget/Closed.zip", checksum: "a"),'
binary_target "$(repo local-binary)" '.binaryTarget(name: "Local", path: "Frameworks/Local.xcframework"),'
named_binary="$(repo named-binary)"
binary_target "${named_binary}" '.binaryTarget(name: "Local", path: "Frameworks/Local.xcframework"),'
notice "${named_binary}" "  Prebuilt at Packages/Kit/Frameworks/Local.xcframework."
longer_binary="$(repo longer-binary)"
binary_target "${longer_binary}" '.binaryTarget(name: "Local", path: "Frameworks/Local.xcframework"),'
notice "${longer_binary}" "  Prebuilt at Packages/Kit/Frameworks/Local.xcframework-old/."
unreadable_binary="$(repo unreadable-binary)"
printf '%s\n' '.binaryTarget(name: "Closed", url: "https://example.com/Closed.zip"' \
  >"${unreadable_binary}/Packages/Kit/Package.swift"
remote_in_project="$(repo remote-in-project)"
project "${remote_in_project}" "${local_kit}" \
  '    { "kind": "remote", "repository": "https://github.com/acme/gadget.git", "version": { "version": "1.0.0", }, },'
local_elsewhere="$(repo local-elsewhere)"
project "${local_elsewhere}" "${local_kit}" '    { "kind": "local", "path": "Vendor/Gadget", },'
unreadable_project="$(repo unreadable-project)"
echo '{ "packages": [ ' >"${unreadable_project}/App.xcodeproj/project.xcproj"
no_revision="$(repo no-revision)"
edit "${no_revision}/NOTICE" 's/^  At revision .*$/  At its latest revision./'
two_revisions="$(repo two-revisions)"
notice "${two_revisions}" "  Or at revision ${other_revision}."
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
  "Packages/Other's manifest depends on https://github.com/acme/gadget, which no Package.resolved beside it pins" \
  gate "${unpinned}"
expect_output fail "a remote dependency the Package.resolved beside it doesn't pin" \
  "Packages/Kit's manifest depends on https://github.com/acme/gadget, which no Package.resolved beside it pins" \
  gate "${unpinned_beside}"
expect_output fail "a remote dependency only the manifest for Swift 6, Package@swift-6.swift, declares" \
  "Packages/Kit's manifest depends on https://github.com/acme/gadget, which no Package.resolved beside it pins" \
  gate "${versioned_dependency}"
expect_output fail "a dependency on a git repository on this Mac" \
  "Packages/Kit's manifest depends on /tmp/kit-local.git, a git repository on this Mac" gate "${local_git}"
expect_output fail "a file of code directly in a ThirdParty/" \
  "Packages/Kit/ThirdParty/stb_image.h is directly in ThirdParty/, where only README.md and license texts go" \
  gate "${loose_file}"
expect_output fail "vendored code the NOTICE doesn't name" \
  "Packages/Kit/ThirdParty/newcode is vendored code no NOTICE component names" gate "${new_vendored}"
expect_exit pass "a folder git ignores in a ThirdParty/" gate "${ignored_vendored}"
expect_output fail "a registry package's pin, which has no location" \
  "acme.gadget is pinned with no location" gate "${registry_pin}"
expect_output fail "a pin whose location holds a line break and a separator" \
  "Packages/Kit/Package.resolved has a pin whose location, version or revision holds a control character" \
  gate "${forged_pin}"
expect_output fail "a pin without its location" "widget is pinned with no location" \
  gate "${no_location}"
expect_output fail "a registry package in a manifest" \
  "Packages/Kit's manifest depends on acme.gadget from a registry" \
  gate "${registry_package}"
readonly unlisted="downloads the binary target Closed from https://example.com/Closed.xcframework.zip, which no NOTICE component's Source gives"
expect_output fail "a binary target downloaded from where no NOTICE Source is" \
  "Packages/Kit's manifest ${unlisted}" gate "${workdir}/unlisted-binary"
expect_exit pass "a binary target downloaded from under a NOTICE Source" gate "${workdir}/listed-binary"
expect_output fail "a binary target whose name and address are made at run time" \
  "Packages/Kit's manifest ${unlisted}" gate "${workdir}/made-binary"
expect_output fail "a binary target with a parenthesis before its address" \
  "Packages/Kit's manifest ${unlisted}" gate "${workdir}/parenthesis-binary"
expect_output fail "a binary target whose address climbs out of a NOTICE Source" \
  "Packages/Kit's manifest downloads the binary target Closed from https://github.com/acme/widget/../../evil/Closed.zip, an address with a dot segment" \
  gate "${workdir}/climbing-binary"
readonly unplain="an address with a character other than letters, digits and . _ ~ / -, or not on https:"
for binary in encoded backslash accented; do
  expect_output fail "a binary target whose address isn't plain: ${binary}" "${unplain}" gate "${workdir}/${binary}-binary"
done
expect_output fail "a binary target whose address holds a tab" \
  "Packages/Kit's manifest has a binary target whose name, address or path holds a control character" \
  gate "${workdir}/tab-binary"
expect_output fail "a binary target whose address holds a line break and a separator" \
  "Packages/Kit's manifest has a binary target whose name, address or path holds a control character" \
  gate "${workdir}/forged-binary"
expect_output fail "a binary target with no name" "Packages/Kit's manifest has a binary target with no name" \
  gate "${workdir}/nameless-binary"
expect_output fail "a binary target in the repository the NOTICE doesn't name" \
  "Packages/Kit's manifest has the binary target Local at Packages/Kit/Frameworks/Local.xcframework, which no NOTICE component names" \
  gate "${workdir}/local-binary"
expect_exit pass "a binary target in the repository a NOTICE component names, ending a sentence" \
  gate "${named_binary}"
expect_output fail "a binary target the NOTICE names only inside a longer path" \
  "Packages/Kit's manifest has the binary target Local at Packages/Kit/Frameworks/Local.xcframework, which no NOTICE component names" \
  gate "${longer_binary}"
expect_output fail "a binary target in the manifest for Swift 6, Package@swift-6.swift, which SwiftPM reads" \
  "Packages/Kit's manifest ${unlisted}" gate "${versioned_binary}"
expect_output fail "a manifest SwiftPM can't evaluate" \
  "SwiftPM can't evaluate Packages/Kit's manifest" gate "${unreadable_binary}"
expect_output fail "a remote package the Xcode project adds" \
  "App.xcodeproj/project.xcproj adds the remote package https://github.com/acme/gadget.git" gate "${remote_in_project}"
expect_output fail "a local package the Xcode project adds from outside Packages/" \
  "App.xcodeproj/project.xcproj adds the local package Vendor/Gadget, outside Packages/" gate "${local_elsewhere}"
expect_output fail "an Xcode project plutil can't read" \
  "plutil can't read App.xcodeproj/project.xcproj" gate "${unreadable_project}"
expect_output fail "a model whose lines name no revision" \
  "the model from https://huggingface.co/acme/big-model names no one revision" gate "${no_revision}"
expect_output fail "a model whose lines name two revisions" \
  "the model from https://huggingface.co/acme/big-model names no one revision" gate "${two_revisions}"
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
expect_output fail "a NOTICE line holding a control character, which could forge a field" \
  "holds a control character, which could forge a component's fields" gate "${forged_source}"
expect_output fail "a Package.resolved whose pins can't be read" \
  "Packages/Kit/Package.resolved has pins jq can't read" gate "${old_resolved}"
expect_output fail "a version 1 Package.resolved with an empty list of pins beside its own" \
  "Packages/Kit/Package.resolved has pins jq can't read" gate "${decoy_pins}"
expect_output fail "a NOTICE that lists no component" "the NOTICE lists no component" \
  gate "${nothing_listed}"
expect_output fail "a repository with nothing to hold the NOTICE to" \
  "found no package or vendored code the app ships, so nothing was checked" \
  gate "${nothing_shipped}"

finish_tests
