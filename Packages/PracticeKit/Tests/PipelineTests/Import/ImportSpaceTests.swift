import Foundation
import Pipeline
import Testing

/// Whether the songs waiting fit in the space free on the library's disk,
/// with the separator's download still to come there: said only when
/// they don't.
struct ImportSpaceTests {
    private static let megabyte: Int64 = 1_000_000

    /// A case: the songs waiting, the download still to come onto the
    /// library's disk and the space free there, in megabytes, and
    /// whether it is too little.
    struct Case: Sendable, CustomTestStringConvertible {
        let songs: Int64
        let separator: Int64
        let free: Int64?
        let isShort: Bool
        var testDescription: String {
            "\(songs) MB of songs, \(separator) MB to download, \(free.map(String.init) ?? "unknown") MB free"
        }
    }

    @Test(arguments: [
        Case(songs: 300, separator: 0, free: 1_000, isShort: false),
        Case(songs: 300, separator: 673, free: 2_000, isShort: false),
        Case(songs: 300, separator: 0, free: nil, isShort: false),
        Case(songs: 0, separator: 673, free: 100, isShort: false),
        Case(songs: 300, separator: 673, free: 800, isShort: true),
        Case(songs: 1_200, separator: 0, free: 800, isShort: true),
    ])
    func itIsSaidOnlyWhenTheSongsDontFit(_ given: Case) {
        // Arrange
        let separator = given.separator * Self.megabyte
        let space = ImportSpace(
            songs: given.songs * Self.megabyte, separator: separator,
            measured: given.free.map {
                ImportSpace.Measured(free: $0 * Self.megabyte, separatorToCome: separator)
            })

        // Act
        let shortage = space.shortage

        // Assert
        #expect((shortage != nil) == given.isShort)
    }

    @Test func aShortageSaysWhatEachNeedsAndWhatToDo() {
        // Arrange
        let size = { (megabytes: Int64) in (megabytes * Self.megabyte).formatted(.fileSize) }
        let withTheSeparator = ImportSpace(
            songs: 300 * Self.megabyte, separator: 673 * Self.megabyte,
            measured: .init(free: 800 * Self.megabyte, separatorToCome: 673 * Self.megabyte))
        let songsAlone = ImportSpace(
            songs: 1_200 * Self.megabyte, separator: 0,
            measured: .init(free: 800 * Self.megabyte, separatorToCome: 0))

        // Act
        let said = (withTheSeparator.shortage, songsAlone.shortage)

        // Assert
        #expect(
            said.0
                == "These songs need about \(size(300)), and the instrument separator's download \(size(673)) more, but only \(size(800)) is free on your library's disk. Free up some space on it, or import fewer songs at a time."
        )
        #expect(
            said.1
                == "These songs need about \(size(1_200)), but only \(size(800)) is free on your library's disk. Free up some space on it, or import fewer songs at a time."
        )
    }

    /// What the separator's download brings since the space was measured
    /// comes out of the space free: as it downloads, the songs that
    /// didn't fit still don't, and once it is in, they don't either.
    @Test(arguments: [673, 270, 0] as [Int64])
    func theDownloadSinceTheSpaceWasMeasuredIsOutOfIt(stillToCome: Int64) throws {
        // Arrange: 1.5 GB free with all 673 MB to come, 1.2 GB of songs
        let space = ImportSpace(
            songs: 1_200 * Self.megabyte, separator: stillToCome * Self.megabyte,
            measured: .init(free: 1_500 * Self.megabyte, separatorToCome: 673 * Self.megabyte))

        // Act
        let shortage = try #require(space.shortage)

        // Assert: the space free said is what is left of it now
        let free = ((1_500 - 673 + stillToCome) * Self.megabyte).formatted(.fileSize)
        #expect(shortage.contains("only \(free) is free"))
    }
}
