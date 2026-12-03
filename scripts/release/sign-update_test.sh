#!/usr/bin/env bash
#
# Tests for sign-update.swift: its signature verifies with the matching public
# key, and a key in the wrong shape is refused.
#
# Usage:
#   scripts/release/sign-update_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/sign-update.swift"

# shellcheck source=../lib/testing.sh
source "${here}/../lib/testing.sh"

# A fresh key pair: the private seed and public key, base64, as Sparkle's
# generate_keys makes them.
cat >"${workdir}/keys.swift" <<'SWIFT'
import CryptoKit
let key = Curve25519.Signing.PrivateKey()
print(key.rawRepresentation.base64EncodedString())
print(key.publicKey.rawRepresentation.base64EncodedString())
SWIFT
keys="$(swift "${workdir}/keys.swift")"
private_key="$(sed -n 1p <<<"${keys}")"
public_key="$(sed -n 2p <<<"${keys}")"
printf 'an update archive' >"${workdir}/update.zip"

# Whether the signature sign-update printed verifies for the archive.
cat >"${workdir}/verify.swift" <<'SWIFT'
import CryptoKit
import Foundation
let args = CommandLine.arguments
let key = try Curve25519.Signing.PublicKey(rawRepresentation: Data(base64Encoded: args[1])!)
let signature = Data(base64Encoded: args[2])!
let archive = FileManager.default.contents(atPath: args[3])!
exit(key.isValidSignature(signature, for: archive) ? 0 : 1)
SWIFT

signed() {
  local attributes signature
  attributes="$(swift "${script}" "${workdir}/update.zip" <<<"${private_key}")"
  [[ ${attributes} == *'length="17"'* ]] || return 1
  signature="$(sed -E 's/.*edSignature="([^"]+)".*/\1/' <<<"${attributes}")"
  swift "${workdir}/verify.swift" "${public_key}" "${signature}" "${workdir}/update.zip"
}

wrong_key() {
  swift "${script}" "${workdir}/update.zip" <<<"bm90IGEga2V5"
}

no_archive() {
  swift "${script}" <<<"${private_key}"
}

expect_exit pass "a signature that verifies, with the archive's length" signed
expect_exit fail "a key that is not a 32-byte seed" wrong_key
expect_exit fail "no archive" no_archive

finish_tests
