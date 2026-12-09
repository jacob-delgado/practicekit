import Foundation
import Testing
import Theory
import Tuner

struct TuningTargetTests {
    /// Standard's low E, 82.41 Hz.
    private static let lowE = 82.41

    @Test func theTunerStartsFindingTheStringItself() {
        // Act
        let target = TuningTarget()

        // Assert
        #expect(target.choice == .auto)
        #expect(target.tuning == .standard)
    }

    @Test func aChosenStringIsMeasuredFromHoweverFarOffTheSoundIs() throws {
        // Arrange: C♯ standard on a guitar still in standard, its low
        // string chosen
        var target = TuningTarget(tuning: .cSharpStandard)
        let lowString = try #require(target.tuning.strings.first)
        let found = target.reading(hertz: Self.lowE, pitchOfA: .standard)

        // Act
        target.choose(.string(lowString))
        let reading = target.reading(hertz: Self.lowE, pitchOfA: .standard)

        // Assert: found, the low E is nearest the 5th string's F♯; chosen,
        // it is the 6th string, three half steps sharp
        #expect(found.string?.number == 5)
        #expect(reading.string == lowString)
        #expect(abs((reading.cents ?? 0) - 300) < 0.2)
        #expect(reading.advice == "This is E: loosen it down to C♯")
    }

    @Test func choosingATuningGoesBackToFindingTheString() throws {
        // Arrange
        var target = TuningTarget()
        target.choose(.string(try #require(target.tuning.strings.first)))

        // Act
        target.choose(GuitarTuning.dropD)

        // Assert
        #expect(target.tuning == .dropD)
        #expect(target.choice == .auto)
    }

    @Test func autoGoesBackToFindingTheString() throws {
        // Arrange: the low string chosen
        var target = TuningTarget()
        target.choose(.string(try #require(target.tuning.strings.first)))

        // Act
        target.choose(.auto)

        // Assert: the A string is found again
        #expect(target.choice == .auto)
        #expect(target.reading(hertz: 110, pitchOfA: .standard).string?.number == 5)
    }

    @Test func anotherOctaveOfAChosenStringsNoteSaysToPlayThatString() throws {
        // Arrange: the low E chosen
        var target = TuningTarget()
        target.choose(.string(try #require(target.tuning.strings.first)))

        // Act: the top E string heard, two octaves higher
        let reading = target.reading(hertz: Self.lowE * 4, pitchOfA: .standard)

        // Assert
        #expect(!reading.isInTune)
        #expect(reading.advice == "This is a higher E: play the 6th string")
    }

    @Test(arguments: [(1, "1st"), (2, "2nd"), (3, "3rd"), (4, "4th"), (6, "6th")])
    func aStringIsNamedByItsNumberAsGuitaristsCount(number: Int, name: String) throws {
        // Act
        let string = try #require(GuitarTuning.standard.strings.first { $0.number == number })

        // Assert
        #expect(string.ordinal == name)
    }
}
