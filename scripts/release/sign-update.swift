// Signs an update for Sparkle: prints the archive's EdDSA (Ed25519)
// signature and length as appcast attributes, the way Sparkle's sign_update
// does, using only Apple's CryptoKit, so nothing third-party runs beside the
// private key.
//
// Usage:
//   swift scripts/release/sign-update.swift <archive> < private-key
//
// The private key is what Sparkle 2's `generate_keys -x` exports: the base64
// of a 32-byte Ed25519 seed. It is read from standard input, never from an
// argument, so it stays out of the process list and the run's log.
import CryptoKit
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("sign-update: \(message)\n".utf8))
    exit(1)
}

let arguments = CommandLine.arguments.dropFirst()
guard arguments.count == 1, let path = arguments.first else {
    fail("usage: sign-update.swift <archive> < private-key")
}
let keyText = (String(bytes: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8) ?? "")
    .trimmingCharacters(in: .whitespacesAndNewlines)
guard let seed = Data(base64Encoded: keyText), seed.count == 32 else {
    fail(
        "the private key is not the base64 of a 32-byte Ed25519 seed (Sparkle 2's generate_keys -x)"
    )
}
guard let archive = FileManager.default.contents(atPath: path) else {
    fail("cannot read \(path)")
}
do {
    let key = try Curve25519.Signing.PrivateKey(rawRepresentation: seed)
    let signature = try key.signature(for: archive).base64EncodedString()
    print("sparkle:edSignature=\"\(signature)\" length=\"\(archive.count)\"")
} catch {
    fail("signing failed: \(error)")
}
