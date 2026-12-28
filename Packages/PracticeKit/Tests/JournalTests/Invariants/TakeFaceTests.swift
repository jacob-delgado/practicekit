import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// A take's faces: the Key it was recorded in, and its pull toward the
/// tuner, each as the player can make it.
@MainActor
struct TakeFaceTests {
    @Test func aTakeKeptInAKeyBeyondAnOctaveIsFound() throws {
        // Arrange: a take in a Key no Key control offers, as a damaged
        // row might hold
        let journal = try Journal.inMemory()
        let song = SongID()
        try journal.know(song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addTake(
            TakeFacts(
                sourceStartStemFrame: 0, speed: 1, pitch: PlayedPitch(keyShift: .up(13)),
                recordedAt: .now),
            of: song, recordedBy: sam)

        // Act
        let violations = try journal.invariantViolations()

        // Assert
        #expect(violations.map(\.rule) == ["face TakeRecord.key"])
    }

    /// A pull Match Your Tuner never makes: cents written as semitones,
    /// a semitone or more, or less than a tuner hears.
    @Test(arguments: [17, -1, 0.01])
    func aTakePulledAsTheTunerNeverPullsIsFound(semitones: Double) throws {
        // Arrange
        let journal = try Journal.inMemory()
        let song = SongID()
        try journal.know(song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addTake(
            TakeFacts(
                sourceStartStemFrame: 0, speed: 1,
                pitch: PlayedPitch(keyShift: .none, tuningCorrectionSemitones: semitones),
                recordedAt: .now),
            of: song, recordedBy: sam)

        // Act
        let violations = try journal.invariantViolations()

        // Assert
        #expect(violations.map(\.rule) == ["face TakeRecord.tuning"])
    }
}
