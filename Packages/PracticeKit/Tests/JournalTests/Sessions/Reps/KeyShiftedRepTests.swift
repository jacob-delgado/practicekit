import Foundation
import Journal
import PracticeVocabulary
import SwiftData
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// A run played with the song moved from its recorded key: not the song
/// in the band's key, so the run keeps how far.
@MainActor
struct KeyShiftedRepTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    /// `person`'s session of Song A in `journal`, its reps played with Key
    /// moved by each of `shifts`: the step they're in.
    private static func play(
        shifted shifts: [Int], by person: Person, in journal: Journal
    ) throws -> SessionStep {
        let session = try journal.startSession(
            for: person, plannedMinutes: 10, song: songA, steps: [(.song, 10)], at: noon)
        let step = try #require(session.orderedSteps.first)
        for (offset, shift) in shifts.enumerated() {
            try journal.recordRep(
                clean: true, coldRun: offset == 0, tempoBPM: 80, keyShiftSemitones: shift,
                in: step, at: noon + Double(offset + 1) * 20)
        }
        return step
    }

    @Test func eachRunKeepsHowFarKeyMovedTheSong() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.play(shifted: [1, 0, -2], by: sam, in: journal)

        // Act
        let shifts = try journal.keyShifts(ofRepsIn: step)

        // Assert: the run in the recorded key keeps none
        #expect(step.orderedReps.map { shifts[$0.id] } == [1, nil, -2])
    }

    @Test func removingAPersonRemovesTheirRunsKeys() throws {
        // Arrange: Ana's and Sam's runs with Key moved
        let journal = try Journal(storage: .inMemory)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let anasStep = try Self.play(shifted: [2], by: ana, in: journal)
        _ = try Self.play(shifted: [3], by: sam, in: journal)

        // Act
        try journal.remove(sam)

        // Assert: Ana's alone is left
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<KeyShiftedRep>()) == 1)
        #expect(try journal.keyShifts(ofRepsIn: anasStep).values.sorted() == [2])
    }
}
