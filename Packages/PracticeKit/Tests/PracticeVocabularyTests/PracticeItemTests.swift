import PracticeVocabulary
import Testing

struct PracticeItemTests {
    @Test(arguments: [
        PracticeItem.song(SongID()), .section(id: "verse-id"),
        .scale(id: "F-major-3"), .change(id: "G→C"),
    ])
    func anItemsKeyNamesIt(item: PracticeItem) {
        // Act
        let read = PracticeItem(key: item.key)

        // Assert
        #expect(read == item)
    }

    @Test func aKeyThatNamesNoItemReadsAsNone() {
        // Act & Assert
        #expect(PracticeItem(key: "lesson:Tuesday") == nil)
        #expect(PracticeItem(key: "no colon") == nil)
    }

    @Test(arguments: ["song:Songs/Harbor Road", "song:\(SongID().folderName.lowercased())"])
    func aSongKeyThatIsNoSongsIDReadsAsNone(key: String) {
        // Act
        let read = PracticeItem(key: key)

        // Assert: a song is named by its ID, spelled as its folder is
        #expect(read == nil)
    }
}
