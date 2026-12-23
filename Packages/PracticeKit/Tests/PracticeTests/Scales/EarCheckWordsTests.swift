import Practice
import Testing
import Theory

/// What the ear check says as it goes, and after: the note to listen for
/// and what to do next when missed, the result said once done.
struct EarCheckWordsTests {
    private static let mixolydian = ScaleStep(
        Scale(key: PitchClass(7), type: .mixolydian), .number(1))
    private static let rounds = Array(repeating: EarCheck.Sound.mode, count: EarCheck.roundCount)

    /// A check of `rounds`, after `missesBefore` missed in a row, done
    /// with `right` of them right.
    private static func done(right: Int, missesBefore: Int = 0) -> EarCheck {
        let check = EarCheck(rounds: rounds, missesBefore: missesBefore)
        return rounds.indices.reduce(check) { $0.answering($1 < right ? .mode : .majorOrMinor) }
    }

    @Test(arguments: [
        (ScaleType.mixolydian, 7, "F♯ in G major, F in G Mixolydian"),
        (.dorian, 2, "B♭ in D natural minor, B in D Dorian"),
        (.lydian, 5, "B♭ in F major, B in F Lydian"),
    ])
    func theNoteToListenForIsTheOneTheModeChanges(type: ScaleType, home: Int, words: String) {
        // Arrange
        let step = ScaleStep(Scale(key: PitchClass(home), type: type), .number(1))

        // Act
        let listenFor = step.earListenFor

        // Assert
        #expect(listenFor == words)
    }

    @Test func aPassSaysSo() {
        // Act
        let status = Self.mixolydian.earStatus(Self.done(right: 9), isPassed: true)

        // Assert
        #expect(status == "Ear: 9 of 10 right. Passed.")
    }

    @Test func aMissNamesTheNoteToListenForAndTriesAgain() {
        // Arrange
        let missed = Self.done(right: 7)

        // Act
        let status = Self.mixolydian.earStatus(missed, isPassed: false)
        let title = Self.mixolydian.earStartTitle(after: missed, isPassed: false)

        // Assert
        #expect(
            status
                == "Ear: 7 of 10 right; it needs 9. Listen for F♯ in G major, F in G Mixolydian: hear the two again, then try again."
        )
        #expect(title == "Try Again")
    }

    @Test func aSecondMissInARowSaysToComeBackTomorrow() {
        // Arrange
        let missedAgain = Self.done(right: 6, missesBefore: 1)

        // Act
        let status = Self.mixolydian.earStatus(missedAgain, isPassed: false)

        // Assert
        #expect(
            status
                == "Ear: 6 of 10 right; it needs 9. Listen for F♯ in G major, F in G Mixolydian: hear the two again, then come back tomorrow, as an ear often hears it after a night's sleep."
        )
    }

    @Test func aMissedCheckAfterAPassSaysItStaysPassed() {
        // Arrange
        let missed = Self.done(right: 7)

        // Act
        let status = Self.mixolydian.earStatus(missed, isPassed: true)
        let title = Self.mixolydian.earStartTitle(after: missed, isPassed: true)

        // Assert
        #expect(status == "Ear: 7 of 10 right this time; it stays passed.")
        #expect(title == "Check Again")
    }
}
