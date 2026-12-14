import Foundation
import Testing
import Theory

struct KeyShiftTests {
    @Test(arguments: [
        (KeyShift.up(2), 2), (KeyShift.down(1), -1), (KeyShift.none, 0),
        (KeyShift.up(2).down(by: 3), -1), (KeyShift.down(1).reversed, 1),
    ])
    func aShiftCountsWholeSemitonesUpOrDown(shift: KeyShift, semitones: Int) {
        // Act
        let counted = shift.semitones

        // Assert
        #expect(counted == semitones)
    }

    @Test func keyUpAndDownMoveASongAtMostAnOctaveEitherWay() {
        // Act
        let past = (KeyShift.up(12).raised, KeyShift.down(12).lowered)
        let within = (KeyShift.up(2).raised, KeyShift.none.lowered)

        // Assert
        #expect(KeyShift.playable == KeyShift.down(12)...KeyShift.up(12))
        #expect(past == (.up(12), .down(12)))
        #expect(within == (.up(3), .down(1)))
    }

    @Test func aShiftStepsAFretAtATime() {
        // Act
        let shifts = Array(stride(from: KeyShift.down(1), through: .up(2), by: 1))

        // Assert
        #expect(shifts == [.down(1), .none, .up(1), .up(2)])
        #expect(KeyShift.down(1).distance(to: .up(2)) == 3)
    }

    @Test func aShiftIsSavedAsTheBareNumberItAlwaysWas() throws {
        // Arrange
        struct Saved: Codable, Equatable { var keyShift: KeyShift }

        // Act
        let json = String(
            bytes: try JSONEncoder().encode(Saved(keyShift: .down(2))), encoding: .utf8)
        let read = try JSONDecoder().decode(Saved.self, from: Data(#"{"keyShift":3}"#.utf8))

        // Assert
        #expect(json == #"{"keyShift":-2}"#)
        #expect(read == Saved(keyShift: .up(3)))
    }

    @Test(arguments: [
        (KeyShift.up(1), "a half step up"), (.down(2), "a whole step down"),
        (.up(3), "3 half steps up"), (.down(12), "an octave down"),
    ])
    func aShiftIsSaidInSteps(shift: KeyShift, words: String) {
        // Act & Assert
        #expect(shift.said == words)
    }

    @Test func anyShiftReadFromAFileIsSaid() {
        // Arrange: past what Key offers, as a damaged report could hold
        let shift = KeyShift(semitones: .min)

        // Act & Assert
        #expect(shift.said == "\(Int.min.magnitude) half steps down")
    }

    @Test func theSongAsRecordedSaysNothing() {
        // Act & Assert
        #expect(KeyShift.none.said == nil)
    }

    @Test(arguments: [(KeyShift.none, KeyShift.up(1)), (.up(1), .up(1)), (.down(2), .down(2))])
    func theRecordedKeyOrTheTuningsShiftIsTheBandsKey(_ key: KeyShift, _ bandsKey: KeyShift) {
        // Act & Assert
        #expect(key.isTheBandsKey(matching: bandsKey))
    }

    @Test(arguments: [(KeyShift.up(2), KeyShift.up(1)), (.up(1), .none), (.up(12), .none)])
    func anyOtherMoveIsntTheBandsKey(_ key: KeyShift, _ bandsKey: KeyShift) {
        // Act & Assert
        #expect(!key.isTheBandsKey(matching: bandsKey))
    }
}
