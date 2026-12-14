import Practice
import Testing
import Theory

/// What keeps the song off a run that tests it, said before the run.
struct OffForTheTestTests {
    @Test func keyMovedOffTheBandsKeySaysHowFarAndWhatTheRunWontCountToward() throws {
        // Arrange
        let aMinor = ModalScale(home: try #require(PitchClass(name: "A")), mode: .aeolian)
        let off = OffForTheTest([.key(.up(1), recorded: aMinor)])

        // Act
        let said = off.said(daysNeeded: 2)

        // Assert
        #expect(said == "Key is up 1 fret (B♭ minor), so this run won't count toward the 2 days.")
    }

    @Test func everythingOffIsSaidInOneSentence() {
        // Arrange
        let off = OffForTheTest([
            .speed(bpm: 96, fullSpeedBPM: 120), .key(.down(2), recorded: nil),
            .focus(band: "Lows"), .guitarOn,
        ])

        // Act
        let said = off.said(daysNeeded: 2)

        // Assert
        #expect(
            said
                == "The song plays at 96 of 120 BPM, Key is down 2 frets, only the Lows are "
                + "heard and the song's guitar is on, so this run won't count toward the 2 days.")
    }

    @Test(arguments: [
        (OffForTheTest.Setting.speed(bpm: nil, fullSpeedBPM: nil), "The song isn't at full speed"),
        (.bandLeftOut, "Part of the band is left out"),
        (.key(.up(12), recorded: nil), "Key is an octave up"),
    ])
    func eachSettingOffIsSaidPlainly(setting: OffForTheTest.Setting, said: String) {
        // Act
        let words = OffForTheTest([setting]).said(daysNeeded: 3)

        // Assert
        #expect(words == said + ", so this run won't count toward the 3 days.")
    }

    @Test func nothingOffSaysNothing() {
        // Act
        let said = OffForTheTest([]).said(daysNeeded: 2)

        // Assert
        #expect(said == nil)
    }
}
