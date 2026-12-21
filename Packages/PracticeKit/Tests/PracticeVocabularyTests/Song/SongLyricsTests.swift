import PracticeVocabulary
import Testing

struct SongLyricsTests {
    @Test(arguments: [(0.0, nil as Int?), (10.0, 0), (19.99, 0), (20.0, 1), (500.0, 2)])
    func theLineBeingSungIsTheLastToHaveStarted(time: Double, line: Int?) {
        // Arrange
        let lyrics = SongLyrics(lines: [
            .init(time: 10, text: "A"), .init(time: 20, text: "B"), .init(time: 30, text: "C"),
        ])

        // Act & Assert
        #expect(lyrics.lineIndex(at: time) == line)
    }

    @Test func lyricsWithALineOfNoTimeAreNotTimed() {
        // Arrange
        let lyrics = SongLyrics(lines: [.init(time: 10, text: "A"), .init(time: nil, text: "B")])

        // Act & Assert
        #expect(!lyrics.isTimed)
        #expect(lyrics.lineIndex(at: 15) == nil)
    }
}
