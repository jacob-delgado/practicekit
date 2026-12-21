import Foundation
import Library
import Testing

/// A file kept beside a song that was damaged, or saved by a newer
/// PracticeKit: its screen sets it aside and says so.
struct DamagedSongFileTests {
    /// Each file a song keeps, by its name beside the song.
    enum Kept: String, CaseIterable, Sendable {
        case sections = "sections.json"
        case chords = "chords.json"
        case lyrics = "lyrics.lrc"

        func load(from song: URL) throws {
            switch self {
            case .sections: _ = try SectionRigs.load(from: song)
            case .chords: _ = try ChosenChordShapes.load(from: song)
            case .lyrics: _ = try SongLyrics.load(from: song)
            }
        }

        /// Where it is set aside: "sections.damaged.json".
        var setAside: String {
            let name = rawValue.split(separator: ".")
            return "\(name[0]).damaged.\(name[1])"
        }
    }

    /// Bytes that are neither JSON nor UTF-8 text.
    private static let damage = Data([0xFF, 0xFE, 0xFD])

    @Test(arguments: Kept.allCases)
    func aDamagedFileIsSetAsideAndSaid(kept: Kept) throws {
        // Arrange
        let song = try TemporaryFolder()
        defer { song.remove() }
        try Self.damage.write(to: song.url.appending(path: kept.rawValue))

        // Act & Assert
        #expect(throws: SongFile.Failure.damaged(setAside: kept.setAside)) {
            try kept.load(from: song.url)
        }
    }

    @Test(arguments: Kept.allCases)
    func aFileNeverSavedIsNothingSaved(kept: Kept) throws {
        // Arrange
        let song = try TemporaryFolder()
        defer { song.remove() }

        // Act & Assert
        #expect(throws: Never.self) { try kept.load(from: song.url) }
    }
}
