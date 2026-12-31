import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// A row held in hand across a refused write keeps only what is stored:
/// a setlist after a write of its songs, a scale's progress after a pass
/// or a run from memory, a card after an answer, and a person removed
/// after a rep.
extension WriteRolledBackTests {
    @Test func songsWhoseRemovalWasRefusedStayOnTheirSetlist() throws {
        // Arrange
        let store = RefusingStore()
        let (journal, sam) = try Self.journal(on: store)
        let setlist = try journal.addSetlist(named: "Friday", for: sam, at: Self.noon)
        try journal.setSongs([Self.theSong], of: setlist)

        // Act: its songs taken off, refused
        store.refusing { try journal.setSongs([], of: setlist) }

        // Assert: still on it
        #expect(setlist.songIDs == [Self.theSong])

        // Act: renamed
        try journal.rename(setlist, to: "Saturday")

        // Assert: renamed, its song kept
        #expect(try journal.setlists(for: sam).map(\.name) == ["Saturday"])
        #expect(setlist.songIDs == [Self.theSong])
        #expect(try journal.rowCounts()["SetlistEntry"] == 1)
    }

    @Test func aWriteOfSongsThatThrewLeavesItsSetlistsSongsAsTheyWere() throws {
        // Arrange: Friday holding the song; its songs set to the other
        // song and one not in the library, which throws as it is reached
        let store = RefusingStore()
        let (journal, sam) = try Self.journal(on: store)
        let setlist = try journal.addSetlist(named: "Friday", for: sam, at: Self.noon)
        try journal.setSongs([Self.theSong], of: setlist)
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.setSongs([Self.otherSong, SongID()], of: setlist)
        }

        // Act
        try journal.rename(setlist, to: "Saturday")

        // Assert
        #expect(try journal.setlists(for: sam).map(\.name) == ["Saturday"])
        #expect(setlist.songIDs == [Self.theSong])
        #expect(try journal.rowCounts()["SetlistEntry"] == 1)
    }

    /// F major, and the parts of its gate.
    private static let fMajor = "5-major-3"
    private static let gate: Set<String> = ["A", "B", "C"]

    @Test func aGatePartWhosePassWasRefusedIsNotPassed() throws {
        // Arrange: part A of F major's gate passed
        let store = RefusingStore()
        let (journal, sam) = try Self.journal(on: store)
        let progress = try journal.pass(
            "A", of: Self.fMajor, allParts: Self.gate, for: sam, at: Self.noon)

        // Act: part B passed, refused
        store.refusing {
            try journal.pass(
                "B", of: Self.fMajor, allParts: Self.gate, for: sam, at: Self.noon + 60)
        }

        // Assert: A alone passed
        #expect(progress.partsPassed == ["A"])

        // Act: part C passed
        try journal.pass("C", of: Self.fMajor, allParts: Self.gate, for: sam, at: Self.noon + 120)

        // Assert: A and C passed, and kept
        #expect(progress.partsPassed == ["A", "C"])
        #expect(try journal.rowCounts()["GatePartPass"] == 2)
    }

    @Test func aRunFromMemoryWhoseWriteWasRefusedIsNoReview() throws {
        // Arrange: F major passed, then run from memory once
        let store = RefusingStore()
        let (journal, sam) = try Self.journal(on: store)
        var progress: ScaleProgress?
        for part in Self.gate.sorted() {
            progress = try journal.pass(
                part, of: Self.fMajor, allParts: Self.gate, for: sam, at: Self.noon)
        }
        try journal.recordColdRun(of: Self.fMajor, clean: true, for: sam, at: Self.noon + 60)

        // Act: run again, refused
        store.refusing {
            try journal.recordColdRun(of: Self.fMajor, clean: true, for: sam, at: Self.noon + 120)
        }

        // Assert: reviewed by the first run alone
        #expect(progress?.reviewedAt == Self.noon + 60)
        #expect(try journal.rowCounts()["ScaleColdRun"] == 1)
    }

    @Test func aCardAnswerWhoseWriteWasRefusedIsNoAnswer() async throws {
        // Arrange: a card answered right, then again, refused
        let store = RefusingStore()
        let (journal, sam) = try Self.journal(on: store)
        let card = "fretboard.note.6-1"
        try journal.review(card: card, wasRight: true, box: 2, for: sam, at: Self.noon)
        store.refusing {
            try journal.review(card: card, wasRight: false, box: 1, for: sam, at: Self.noon + 60)
        }

        // Act: answered again
        try journal.review(card: card, wasRight: true, box: 3, for: sam, at: Self.noon + 120)

        // Assert: the first and the last
        let day = DateInterval(start: Self.calendar.startOfDay(for: Self.noon), duration: 86_400)
        let answers = try await journal.cardAnswers(for: sam, in: day)
        #expect(answers.map(\.answeredAt) == [Self.noon, Self.noon + 120])
        #expect(try journal.cardBoxes(for: sam) == [card: 3])
        #expect(try journal.rowCounts()["CardAnswer"] == 2)
    }

    @Test func aPersonRemovedAfterARefusedRepLeavesNoRow() async throws {
        // Arrange: Sam's rep kept, then one refused; Alex stays
        let store = RefusingStore()
        let (journal, sam) = try Self.journal(on: store)
        try journal.addPerson(named: "Alex", role: .student)
        let step = try #require(try Self.session(of: sam, in: journal).orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 80), in: step, at: Self.noon + 60)
        store.refusing {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: 90), in: step,
                at: Self.noon + 120)
        }

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert: Alex alone, and none of Sam's rows
        #expect(try journal.people().map(\.name) == ["Alex"])
        let rows = try journal.rowCounts()
        #expect(rows["PracticeSession"] == 0)
        #expect(rows["SessionStep"] == 0)
        #expect(rows["RepRecord"] == 0)
        #expect(try journal.invariantViolations() == [])
    }
}
