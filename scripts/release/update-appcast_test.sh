#!/usr/bin/env bash
#
# Tests for update-appcast.swift: a release becomes the feed's first item
# with what Sparkle needs, and releasing a version again replaces its item.
#
# Usage:
#   scripts/release/update-appcast_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/update-appcast.swift"

# shellcheck source=../lib/testing.sh
source "${here}/../lib/testing.sh"

feed="${workdir}/appcast.xml"

release() { # <version> <signature>
  swift "${script}" "${feed}" --version "$1" \
    --url "https://github.com/o/r/releases/download/v$1/PracticeKit-$1.zip" \
    --signature "$2" --length 1234 --minimum-system 27.0 \
    --notes-url "https://github.com/o/r/releases/tag/v$1"
}

xpath() { # <expression>
  xmllint --xpath "$1" "${feed}" 2>/dev/null
}

first_item_is() { # <version> <signature>
  local version signature length minimum
  version="$(xpath 'string(//item[1]/*[local-name()="version"])')"
  signature="$(xpath 'string(//item[1]/enclosure/@*[local-name()="edSignature"])')"
  length="$(xpath 'string(//item[1]/enclosure/@length)')"
  minimum="$(xpath 'string(//item[1]/*[local-name()="minimumSystemVersion"])')"
  [[ ${version} == "$1" && ${signature} == "$2" && ${length} == 1234 && ${minimum} == 27.0 ]]
}

items_are() { # <count>
  [[ "$(xpath 'count(//item)')" == "$1" ]]
}

expect_exit pass "a first release starts the feed" release 1.0.0 c2lnMQ==
expect_exit pass "its item says what Sparkle needs" first_item_is 1.0.0 c2lnMQ==
expect_exit pass "a newer release comes first" release 1.1.0 c2lnMg==
expect_exit pass "the newer item is first" first_item_is 1.1.0 c2lnMg==
expect_exit pass "releasing 1.1.0 again" release 1.1.0 c2lnMw==
expect_exit pass "replaces its item rather than adding one" items_are 2
expect_exit pass "with the new signature" first_item_is 1.1.0 c2lnMw==
expect_exit fail "a version that is not X.Y.Z" release "1.0; rm -rf" c2lnNA==

finish_tests
