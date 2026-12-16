import Foundation

/// A song's identity, the same wherever its library is opened: the name
/// of its folder in the library, `Songs/<id>/`. A person renames a song
/// by its title, never by its folder, so nothing done in Finder gives one
/// song two identities or two songs one.
public struct SongID: Hashable, Sendable, Codable {
    /// The identifier.
    public let uuid: UUID

    /// The song `uuid` names; a new song's by default.
    public init(_ uuid: UUID = UUID()) {
        self.uuid = uuid
    }

    /// The song a folder named `name` holds: only a name spelled exactly as
    /// ``folderName`` spells an ID, since `UUID(uuidString:)` ignores case
    /// and a case-sensitive disk could otherwise hold one song twice. Nil
    /// for any other name, such as a Finder copy's.
    public init?(folderName name: String) {
        guard let uuid = UUID(uuidString: name), uuid.uuidString == name else { return nil }
        self.uuid = uuid
    }

    /// The name of the song's folder.
    public var folderName: String { uuid.uuidString }
}
