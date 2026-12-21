import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing
import Theory

/// The song "Harbor Road" names in these tests.
private let harborRoad = SongID()
/// The song "Morning Light" names in these tests.
private let morningLight = SongID()

/// A song's chords, kept in the journal for everyone: the progression a
/// person typed, and the chords in time Find Chords found and a person
/// corrected.
@MainActor
struct SongChordsKeptTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    private static func chord(_ symbol: String) throws -> Chord {
        try #require(Chord(symbol: symbol))
    }

    private static func chords(_ symbols: String...) throws -> [Chord] {
        try symbols.map(chord)
    }

    /// `symbols`, a change every two seconds from the start.
    private static func changes(_ symbols: String...) throws -> [ChordTimeline.Change] {
        try symbols.enumerated().map {
            ChordTimeline.Change(time: Double($0.offset) * 2, chord: try chord($0.element))
        }
    }

    @Test func aProgressionIsKeptInOrderWithItsRepeats() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad, morningLight)
        let progression = try Self.chords("G", "D", "G", "C")

        // Act
        try journal.setProgression(progression, of: harborRoad)

        // Assert
        #expect(try journal.progression(of: harborRoad) == progression)
        #expect(try journal.progression(of: morningLight).isEmpty)
    }

    @Test func aProgressionChangedKeepsOnlyTheChordsGiven() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.setProgression(try Self.chords("G", "D", "C"), of: harborRoad)

        // Act
        try journal.setProgression(try Self.chords("Em", "C"), of: harborRoad)

        // Assert
        #expect(try journal.progression(of: harborRoad) == Self.chords("Em", "C"))
        #expect(try journal.invariantViolations() == [])
    }

    @Test func aSongWithNoChordsFoundOrAddedHasNoTimeline() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)

        // Act
        let timeline = try journal.chordTimeline(of: harborRoad)

        // Assert
        #expect(timeline == nil)
    }

    @Test func chordsFoundAreKeptAsFoundUncorrected() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad, morningLight)
        let found = try Self.changes("G", "D", "C")

        // Act
        try journal.keepFoundChords(found, of: harborRoad, at: Self.noon)

        // Assert
        #expect(try journal.chordTimeline(of: harborRoad) == ChordTimeline(changes: found))
        #expect(try journal.chordTimeline(of: morningLight) == nil)
    }

    @Test func noChordsFoundStillCountsAsFound() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)

        // Act
        try journal.keepFoundChords([], of: harborRoad, at: Self.noon)

        // Assert: found, with none to show
        #expect(try journal.chordTimeline(of: harborRoad) == ChordTimeline())
    }

    @Test func aCorrectionIsKeptAsCorrected() throws {
        // Arrange: G D C found, then D renamed Em
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.keepFoundChords(try Self.changes("G", "D", "C"), of: harborRoad, at: Self.noon)
        var corrected = try #require(try journal.chordTimeline(of: harborRoad))
        corrected.rename(1, to: try Self.chord("Em"))

        // Act
        try journal.correctChords(corrected, of: harborRoad, at: Self.noon + 60)

        // Assert
        let kept = try #require(try journal.chordTimeline(of: harborRoad))
        #expect(try kept.changes == Self.changes("G", "Em", "C"))
        #expect(kept.source == .corrected)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func chordsAddedToASongNeverFoundAreReadAsAdded() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)
        var added = ChordTimeline(source: .added)
        added.add(try Self.chord("Am7"), at: 0)

        // Act
        try journal.correctChords(added, of: harborRoad, at: Self.noon)

        // Assert
        #expect(try journal.chordTimeline(of: harborRoad) == added)
        #expect(try journal.chordTimeline(of: harborRoad)?.source == .added)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func everyChordRemovedLeavesAnEmptyTimelineStillCorrected() throws {
        // Arrange: Am7 added by hand, then removed
        let journal = try Journal.inMemory(knowing: harborRoad)
        var timeline = ChordTimeline(source: .added)
        timeline.add(try Self.chord("Am7"), at: 0)
        try journal.correctChords(timeline, of: harborRoad, at: Self.noon)
        timeline.remove(0)

        // Act
        try journal.correctChords(timeline, of: harborRoad, at: Self.noon + 60)

        // Assert: the person's work, none, still asked about before a draft
        let kept = try #require(try journal.chordTimeline(of: harborRoad))
        #expect(kept.changes.isEmpty)
        #expect(kept.source == .added)
    }

    /// A draft found replaces a person's chords only once they said it
    /// may: a window that read the chords before another changed them,
    /// or never read them, can't replace them unasked.
    @Test(arguments: [ChordTimeline.Source.corrected, .added])
    func aDraftFoundDoesntReplaceAPersonsChordsUnasked(source: ChordTimeline.Source) throws {
        // Arrange: chords a person corrected, or added by hand
        let journal = try Journal.inMemory(knowing: harborRoad)
        if source == .corrected {
            try journal.keepFoundChords(try Self.changes("G", "D"), of: harborRoad, at: Self.noon)
        }
        var theirs = try journal.chordTimeline(of: harborRoad) ?? ChordTimeline(source: .added)
        theirs.add(try Self.chord("C"), at: 1)
        try journal.correctChords(theirs, of: harborRoad, at: Self.noon + 60)
        let kept = try journal.chordTimeline(of: harborRoad)

        // Act & Assert
        #expect(throws: Journal.Failure.chordsChanged) {
            try journal.keepFoundChords(
                try Self.changes("A", "E", "D"), of: harborRoad, at: Self.noon + 120)
        }
        #expect(try journal.chordTimeline(of: harborRoad) == kept)
    }

    @Test func findingAgainAsAskedReplacesCorrectionsAndIsNoLongerCorrected() throws {
        // Arrange: found, then corrected
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.keepFoundChords(try Self.changes("G", "D"), of: harborRoad, at: Self.noon)
        var corrected = try #require(try journal.chordTimeline(of: harborRoad))
        corrected.add(try Self.chord("C"), at: 1)
        try journal.correctChords(corrected, of: harborRoad, at: Self.noon + 60)

        // Act: the person said the draft may replace them
        try journal.replaceChords(
            withFound: try Self.changes("A", "E", "D"), of: harborRoad, at: Self.noon + 120)

        // Assert
        let kept = try #require(try journal.chordTimeline(of: harborRoad))
        #expect(kept == ChordTimeline(changes: try Self.changes("A", "E", "D")))
        #expect(try journal.invariantViolations() == [])
    }

    @Test func chordsOfASongTheJournalDoesntKnowAreRefused() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)

        // Act & Assert
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.setProgression(try Self.chords("G"), of: morningLight)
        }
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.keepFoundChords(try Self.changes("G"), of: morningLight, at: Self.noon)
        }
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.correctChords(ChordTimeline(), of: morningLight, at: Self.noon)
        }
        #expect(try journal.progression(of: morningLight).isEmpty)
        #expect(try journal.chordTimeline(of: morningLight) == nil)
    }

    @Test func aSongsKeyHeardAndItsChordsFoundGiveItsLikelyKey() throws {
        // Arrange: heard as C major, with G F C found in it
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.keepHeardKey(ModalScale(home: PitchClass(0), mode: .ionian), ofSong: harborRoad)
        try journal.keepFoundChords(
            try Self.changes("G", "F", "C", "G"), of: harborRoad, at: Self.noon)

        // Act
        let keys = try journal.likelyKeys(of: [harborRoad])

        // Assert
        #expect(keys[harborRoad]?.name == "G Mixolydian")
    }

    @Test func chordsTypedOutweighChordsFoundInTheLikelyKey() throws {
        // Arrange: G F C found, A D E typed
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.keepFoundChords(
            try Self.changes("G", "F", "C", "G"), of: harborRoad, at: Self.noon)
        try journal.setProgression(try Self.chords("A", "D", "E", "A"), of: harborRoad)

        // Act
        let keys = try journal.likelyKeys(of: [harborRoad])

        // Assert
        #expect(keys[harborRoad] == ModalScale(home: PitchClass(9), mode: .ionian))
    }

    @Test func aListOfSongsHasEachLikelyKeyAndNoneWithNothingToGoOn() throws {
        // Arrange: Harbor Road's key chosen, Morning Light with nothing
        let journal = try Journal.inMemory(knowing: harborRoad, morningLight)
        let dorian = ModalScale(home: PitchClass(2), mode: .dorian)
        try journal.chooseKey(dorian, ofSong: harborRoad)

        // Act
        let keys = try journal.likelyKeys(of: [harborRoad, morningLight])

        // Assert
        #expect(keys == [harborRoad: dorian])
    }
}
