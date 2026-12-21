import Foundation
import Library
import PracticeVocabulary
import Testing

/// A file kept beside a song that was damaged, or saved by a newer
/// PracticeKit: its screen sets it aside and says so, and a list of songs
/// shows what it can and leaves it be.
struct DamagedSongFileTests {
    /// Each file a song keeps, by its name beside the song.
    enum Kept: String, CaseIterable, Sendable {
        case sections = "sections.json"
        case chords = "chords.json"
        case foundChords = "chord-timeline.json"
        case tuning = "tuning.json"
        case lyrics = "lyrics.lrc"

        func load(from song: URL) throws {
            switch self {
            case .sections: _ = try SongSections.load(from: song)
            case .chords: _ = try SongChords.load(from: song)
            case .foundChords: _ = try ChordTimeline.load(from: song)
            case .tuning: _ = try SongTuning.load(from: song)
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

    @Test func todaysListOfSectionsLeavesADamagedFileForTheSong() throws {
        // Arrange
        let song = try TemporaryFolder()
        defer { song.remove() }
        let file = song.url.appending(path: Kept.sections.rawValue)
        try Self.damage.write(to: file)

        // Act
        let sections = SongSections.peek(from: song.url)

        // Assert
        #expect(sections == SongSections())
        #expect(FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
    }

    @Test func aSongsLikelyKeyLeavesADamagedFileForTheSong() throws {
        // Arrange: Learn's circle reads every song's chords for its key
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appending(path: Kept.foundChords.rawValue)
        try Self.damage.write(to: file)
        let song = Song(
            id: SongID(), folder: folder.url, stems: nil,
            facts: SongFacts(title: "Song", recordingSeconds: 180, stemsID: UUID()))

        // Act
        let likely = SongKey.likely(of: song)

        // Assert
        #expect(likely == nil)
        #expect(FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
    }
}
