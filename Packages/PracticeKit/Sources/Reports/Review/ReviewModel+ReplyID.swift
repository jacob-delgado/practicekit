import CryptoKit
import Foundation

extension ReviewModel {
    /// A reply's identity: the report it answers and who writes it, each
    /// reviewer's reply being their own.
    public struct ReplyID: Hashable, Sendable {
        /// The report it answers.
        public let report: UUID
        /// Who writes it, as they sign it.
        public let reviewer: String

        /// The reply's identity as one UUID, as Quit knows each thing it
        /// asks about: the same for the same report and reviewer, every
        /// time, and another for another reviewer's reply to the report.
        /// A name-based UUID (RFC 9562, version 8) of the two.
        public var uuid: UUID {
            let name = Data("\(report.uuidString)\n\(reviewer)".utf8)
            var bytes = Array(SHA256.hash(data: name).prefix(16))
            bytes[6] = (bytes[6] & 0x0F) | 0x80
            bytes[8] = (bytes[8] & 0x3F) | 0x80
            return UUID(uuid: bytes.withUnsafeBytes { $0.load(as: uuid_t.self) })
        }
    }
}
