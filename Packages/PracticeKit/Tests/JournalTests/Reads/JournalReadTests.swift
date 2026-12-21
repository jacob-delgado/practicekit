import Journal
import PracticeVocabulary
import Testing

/// A value the journal keeps, as a window holds it: changed only once
/// read, so the little a window shows never replaces all it keeps.
struct JournalReadTests {
    private static let chorus = SongSection(name: "Chorus", start: 30, end: 45)

    @Test func aChangeToAValueNotReadIsRefusedAndChangesNothing() {
        // Arrange: a read that failed leaves it unread
        var sections = JournalRead<SongSections>.unread

        // Act & Assert
        #expect(throws: JournalRead<SongSections>.NotRead.self) {
            try sections.change { $0.add(Self.chorus) }
        }
        #expect(sections == .unread)
    }

    @Test func aChangeToAValueReadIsKeptAndHandedBackToSave() throws {
        // Arrange
        var sections = JournalRead.read(SongSections())

        // Act
        let changed = try sections.change { $0.add(Self.chorus) }

        // Assert
        #expect(changed == SongSections([Self.chorus]))
        #expect(sections == .read(SongSections([Self.chorus])))
    }

    @Test func noneReadIsReadUnlikeNoneYet() {
        // Arrange: a song with no lyrics, and one whose lyrics weren't read
        let none = JournalRead<SongLyrics?>.read(nil)
        let notYet = JournalRead<SongLyrics?>.unread

        // Act & Assert
        #expect(none.isRead)
        #expect(!notYet.isRead)
    }

    @Test func aValueMovedStaysReadOrUnreadAsItWas() {
        // Arrange
        let read = JournalRead.read(3)
        let unread = JournalRead<Int>.unread

        // Act
        let movedRead = read.map { $0 + 1 }
        let movedUnread = unread.map { $0 + 1 }

        // Assert
        #expect(movedRead == .read(4))
        #expect(movedUnread == .unread)
    }
}
