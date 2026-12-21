import Foundation

/// A section's identity, the same for everyone who practices its song,
/// through a rename or a moved edge: what history, a goal, a report and
/// a reply name a section by.
public struct SectionID: Hashable, Sendable {
    /// The identifier.
    public let uuid: UUID

    /// The section `uuid` names; a new section's by default.
    public init(_ uuid: UUID = UUID()) {
        self.uuid = uuid
    }

    /// The section `text` names, spelled as ``text`` spells an identity,
    /// in either case; nil for text that names none.
    public init?(text: String) {
        guard let uuid = UUID(uuidString: text) else { return nil }
        self.uuid = uuid
    }

    /// The identity as text, as a goal's key and a report carry it.
    public var text: String { uuid.uuidString }
}

extension SectionID: Codable {
    /// Reads the identity from its text; text that names no section is
    /// refused, never read as another section or none.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let id = SectionID(text: text) else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "No section's identity: \(text)")
        }
        self = id
    }

    /// Writes the identity as its text.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(text)
    }
}
