import Foundation
import Library
import Testing

struct SongLyricsTests {
    @Test func stampedLinesAreReadInTimeOrder() {
        // Arrange
        let text = """
            [ar:Someone]
            [ti:A Song]
            [00:17.12] First line
            [00:21.5]Second line
            [01:02.345]Third line
            """

        // Act
        let lyrics = SongLyrics(lrc: text)

        // Assert: tags skipped, times read whatever the digits
        #expect(lyrics.lines.map(\.text) == ["First line", "Second line", "Third line"])
        #expect(lyrics.lines.map(\.time) == [17.12, 21.5, 62.345])
        #expect(lyrics.isTimed)
    }

    @Test func aLineUnderSeveralStampsIsSungEachTime() {
        // Act
        let lyrics = SongLyrics(lrc: "[00:10.00][01:10.00]Chorus\n[00:20.00]Verse\n")

        // Assert
        #expect(lyrics.lines.map(\.text) == ["Chorus", "Verse", "Chorus"])
        #expect(lyrics.lines.map(\.time) == [10, 20, 70])
    }

    @Test func anOffsetShowsLinesSooner() {
        // Act
        let lyrics = SongLyrics(lrc: "[offset:+500]\n[00:10.00]Line\n[00:00.20]Start\n")

        // Assert: never before the song starts
        #expect(lyrics.lines.map(\.time) == [0, 9.5])
    }

    @Test(arguments: [
        "[9999999999999:00.00]Too late\n[00:01.00]Fine\n",
        "[offset:nan]\n[00:01.00]Fine\n",
        "[offset:-1e400]\n[00:01.00]Fine\n",
        "[offset:1e400]\n[00:01.00]Fine\n",
        "[1440:59.99]Too late\n[00:01.00]Fine\n",
    ])
    func aBrokenOrHostileFileCanNeitherCrashNorMisplaceLines(text: String) throws {
        // Act
        let lyrics = SongLyrics(lrc: text)

        // Assert: only sane times survive, and saving them works
        #expect(lyrics.lines.map(\.text) == ["Fine"])
        #expect(lyrics.lines.allSatisfy { ($0.time ?? 0).isFinite && ($0.time ?? 0) <= 86_400 })
        #expect(!lyrics.lrc.isEmpty)
    }

    @Test func savingNeverCrashesOnAnImpossibleTime() {
        // Arrange: times only code could set
        let lyrics = SongLyrics(lines: [
            .init(time: .infinity, text: "A"), .init(time: .nan, text: "B"),
            .init(time: 1e300, text: "C"),
        ])

        // Act & Assert
        #expect(lyrics.lrc == "[00:00.00]A\n[00:00.00]B\n[1440:00.00]C\n")
    }

    @Test func wordStampsAreDropped() {
        // Act
        let lyrics = SongLyrics(lrc: "[00:01.00]<00:01.00>Hello <00:01.50>world\n")

        // Assert
        #expect(lyrics.lines.map(\.text) == ["Hello world"])
    }

    @Test func textWithNoStampsIsPlainLyrics() {
        // Act
        let lyrics = SongLyrics(lrc: "\nOne\n\nTwo\n\n")

        // Assert: blank lines kept between verses, not at the ends
        #expect(lyrics.lines.map(\.text) == ["One", "", "Two"])
        #expect(!lyrics.isTimed)
        #expect(lyrics.lineIndex(at: 5) == nil)
    }

    @Test(arguments: [(0.0, nil as Int?), (10.0, 0), (19.99, 0), (20.0, 1), (500.0, 2)])
    func theLineBeingSungIsTheLastToHaveStarted(time: Double, line: Int?) {
        // Arrange
        let lyrics = SongLyrics(lrc: "[00:10.00]A\n[00:20.00]B\n[00:30.00]C\n")

        // Act & Assert
        #expect(lyrics.lineIndex(at: time) == line)
    }

    @Test func lyricsSurviveBeingSavedAndRead() throws {
        // Arrange
        let song = try TemporaryFolder()
        defer { song.remove() }
        let lyrics = SongLyrics(lines: [
            .init(time: 5.25, text: "Line one"), .init(time: 65.5, text: ""),
            .init(time: 70, text: "Line two"),
        ])

        // Act
        try lyrics.save(to: song.url)

        // Assert
        #expect(try SongLyrics.load(from: song.url) == lyrics)
        #expect(lyrics.lrc == "[00:05.25]Line one\n[01:05.50]\n[01:10.00]Line two\n")
    }

    /// So they aren't looked up again on their own.
    @Test func lyricsRemovedAreRememberedUntilLyricsAreSavedAgain() throws {
        // Arrange
        let song = try TemporaryFolder()
        defer { song.remove() }
        let lyrics = SongLyrics(lines: [.init(time: 5, text: "Line one")])
        try lyrics.save(to: song.url)

        // Act: removed
        try SongLyrics.remove(from: song.url)

        // Assert
        #expect(SongLyrics.wereRemoved(in: song.url))

        // Act: saved again
        try lyrics.save(to: song.url)

        // Assert
        #expect(!SongLyrics.wereRemoved(in: song.url))
    }

    @Test func lyricsNeverSavedWereNeverRemoved() throws {
        // Arrange
        let song = try TemporaryFolder()
        defer { song.remove() }

        // Act
        let removed = SongLyrics.wereRemoved(in: song.url)

        // Assert
        #expect(!removed)
    }

    @Test func removedLyricsAreGone() throws {
        // Arrange
        let song = try TemporaryFolder()
        defer { song.remove() }
        try SongLyrics(lrc: "Words").save(to: song.url)

        // Act
        try SongLyrics.remove(from: song.url)

        // Assert
        #expect(try SongLyrics.load(from: song.url) == nil)
    }
}
