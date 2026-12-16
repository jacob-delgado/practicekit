import PracticeVocabulary
import Testing

/// The song a session in these tests is on, and another.
private let songA = SongID()
private let songB = SongID()

struct PracticeItemTests {
    /// Each kind of step with an item it works on.
    static let kept: [(StepKind, PracticeItem)] = [
        (.song, .song(songA)),
        (.song, .section(id: "verse-id")),
        (.hearIt, .section(id: "verse-id")),
        (.eyesClosed, .song(songA)),
        (.oneItem, .section(id: "verse-id")),
        (.scale, .scale(id: "5-major-3")),
        (.chordChanges, .change(id: "G→C")),
        (.review, .song(songB)),
        (.review, .section(id: "verse-id")),
        (.review, .scale(id: "9-minorPentatonic-1")),
    ]

    @Test(arguments: kept)
    func aStepsItemReadsBackAsTheItemItWasKeptAs(kind: StepKind, item: PracticeItem) {
        // Arrange: kept as the journal keeps it, in a session on Song A
        let stepItem = item.stepItem(for: kind)

        // Act
        let read = PracticeItem(step: kind, item: stepItem, song: songA)

        // Assert
        #expect(read == item)
    }

    @Test func theSessionsOwnSongIsKeptAsNoItem() {
        // Act
        let stepItem = PracticeItem.song(songA).stepItem(for: .song)

        // Assert: a song step on no part works on the session's song
        #expect(stepItem == nil)
    }

    @Test(arguments: [
        (StepKind.tune, PracticeItem.song(songA)), (.scale, .section(id: "verse-id")),
        (.song, .scale(id: "5-major-3")), (.chordChanges, .song(songA)),
    ])
    func anItemAStepCantWorkOnIsKeptAsNone(kind: StepKind, item: PracticeItem) {
        // Act
        let stepItem = item.stepItem(for: kind)

        // Assert
        #expect(stepItem == nil)
    }

    @Test func aReviewOfAScaleSavedBeforeReviewsWereSongsReadsBackAsTheScale() {
        // Arrange
        let item = PracticeItem.scale(id: "5-major-3").key

        // Act
        let read = PracticeItem(step: .review, item: item, song: songA)

        // Assert
        #expect(read == .scale(id: "5-major-3"))
    }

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
