import CryptoKit
import Foundation

extension Journal {
    /// Each column an open counts the rows of, by name ("Goal.kindValue"),
    /// and the raw values this build has for it, as the listing names
    /// them: every stored enum's but the quiz's, which its reads name
    /// unnamed.
    nonisolated package static var knownValues: [String: [String]] {
        Dictionary(
            storedEnumColumns.filter { $0.unnamed == .refused }.map {
                ($0.listed.column, $0.listed.rawValues)
            }
        ) { first, _ in first }
    }

    /// The fingerprint of ``knownValues``, which `journal.version` names
    /// for the build that kept the journal last: only a build whose
    /// values differ may have kept one this build has no case for, so an
    /// open counts them only then (docs/data-model.md, *How it opens*).
    nonisolated package static var knownValuesFingerprint: String {
        knownValuesFingerprint(of: knownValues)
    }

    /// The fingerprint of `known`, each column's raw values by its name:
    /// the SHA-256, in hex, of the columns in order of name, each its
    /// name, then its values in order, each with its length first, so
    /// the order an enum lists its cases in leaves it.
    nonisolated package static func knownValuesFingerprint(of known: [String: [String]]) -> String {
        var bytes = FingerprintBytes()
        bytes.add(known.count)
        for column in known.keys.sorted() {
            let values = (known[column] ?? []).sorted()
            bytes.add(column)
            bytes.add(values.count)
            for value in values { bytes.add(value) }
        }
        return SHA256.hash(data: bytes.data).map { String(format: "%02x", $0) }.joined()
    }
}
