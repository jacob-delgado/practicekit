import PracticeVocabulary
import Testing
import Theory

struct SongTuningTests {
    @Test(arguments: [
        (GuitarTuning.halfStepDown, 0, 0, 1), (.halfStepDown, 2, 2, 1), (.standard, 2, 0, -2),
        (.standard, 2, 2, 0), (.wholeStepDown, 0, 0, 2),
    ])
    func standardTuningMatchesTheSongsShapesAfterAShift(
        tuning: GuitarTuning, recordedCapo: Int, capo: Int, shift: Int
    ) {
        // Act & Assert: a capo at the band's fret plays the band's shapes
        #expect(
            SongTuning(tuning: tuning, recordedCapo: recordedCapo).standardShift(capo: capo)
                == KeyShift(semitones: shift)
        )
    }

    /// A capo the band didn't use is for shapes of the person's own: the
    /// song stays in its key, whatever its tuning.
    @Test(arguments: [
        (GuitarTuning.standard, 0, 2), (.halfStepDown, 0, 2), (.standard, 2, 3),
    ])
    func aCapoOfYourOwnLeavesTheSongInItsKey(tuning: GuitarTuning, recordedCapo: Int, capo: Int) {
        // Arrange
        let song = SongTuning(tuning: tuning, recordedCapo: recordedCapo)

        // Act & Assert
        #expect(song.playsOwnShapes(capo: capo))
        #expect(song.standardShift(capo: capo) == nil)
        #expect(song.retunedShift(capo: capo) == .none)
    }

    @Test(arguments: [(2, 0, -2), (2, 2, 0), (0, 0, 0)])
    func aRetunedGuitarShiftsOnlyForTheBandsCapo(recordedCapo: Int, capo: Int, shift: Int) {
        // Arrange
        let song = SongTuning(tuning: .dropD, recordedCapo: recordedCapo)

        // Act & Assert
        #expect(song.retunedShift(capo: capo) == KeyShift(semitones: shift))
    }

    @Test(arguments: [
        (
            tuning: GuitarTuning.halfStepDown, recordedCapo: 0, capo: 0,
            reason: "The song is in E♭ standard (half step down)."
        ),
        (tuning: .standard, recordedCapo: 3, capo: 0, reason: "The band's capo is at fret 3."),
        (
            tuning: .halfStepDown, recordedCapo: 2, capo: 2,
            reason: "The song is in E♭ standard (half step down)."
        ),
        (
            tuning: .wholeStepDown, recordedCapo: 3, capo: 0,
            reason: "The song is in D standard (whole step down) and the band's capo is at fret 3."
        ),
    ])
    func aShiftSaysWhatItMatches(
        tuning: GuitarTuning, recordedCapo: Int, capo: Int, reason: String
    ) {
        // Arrange
        let song = SongTuning(tuning: tuning, recordedCapo: recordedCapo)

        // Act
        let said = song.standardShiftReason(capo: capo)

        // Assert
        #expect(said == reason)
    }

    /// Named, as where the song isn't plain: among other songs.
    @Test(arguments: [
        (
            tuning: GuitarTuning.halfStepDown, recordedCapo: 0,
            reason: "Harbor Road is in E♭ standard (half step down)."
        ),
        (
            tuning: .standard, recordedCapo: 3,
            reason: "In Harbor Road, the band's capo is at fret 3."
        ),
        (
            tuning: .wholeStepDown, recordedCapo: 3,
            reason:
                "Harbor Road is in D standard (whole step down) and the band's capo is at fret 3."
        ),
    ])
    func aShiftNamesTheSongWhenAsked(tuning: GuitarTuning, recordedCapo: Int, reason: String) {
        // Arrange
        let song = SongTuning(tuning: tuning, recordedCapo: recordedCapo)

        // Act
        let said = song.standardShiftReason(naming: "Harbor Road")

        // Assert
        #expect(said == reason)
    }

    @Test(arguments: [
        (tuning: GuitarTuning.standard, recordedCapo: 0, capo: 0),
        (tuning: .standard, recordedCapo: 2, capo: 2),
        (tuning: .dropD, recordedCapo: 0, capo: 0),
        (tuning: .standard, recordedCapo: 0, capo: 2),
    ])
    func noShiftSaysNothing(tuning: GuitarTuning, recordedCapo: Int, capo: Int) {
        // Act
        let said = SongTuning(tuning: tuning, recordedCapo: recordedCapo).standardShiftReason(
            capo: capo)

        // Assert
        #expect(said == nil)
    }

    @Test(arguments: [
        (
            tuning: GuitarTuning.halfStepDown, recordedCapo: 0, guitar: GuitarTuning.standard,
            capo: 0,
            reason:
                "The band tuned to E♭ standard (half step down): keep your guitar in standard tuning."
        ),
        (
            tuning: .standard, recordedCapo: 2, guitar: .standard, capo: 0,
            reason: "The band played with a capo on fret 2: play without a capo."
        ),
        (
            tuning: .halfStepDown, recordedCapo: 2, guitar: .standard, capo: 0,
            reason: "The band tuned to E♭ standard (half step down) and played with a capo on "
                + "fret 2: keep your guitar in standard tuning and play without a capo."
        ),
        (
            tuning: .dropD, recordedCapo: 3, guitar: .dropD, capo: 0,
            reason: "The band played with a capo on fret 3: play without a capo."
        ),
        (
            tuning: .halfStepDown, recordedCapo: 2, guitar: .standard, capo: 2,
            reason:
                "The band tuned to E♭ standard (half step down): keep your guitar in standard tuning."
        ),
    ])
    func theBandsKeyOnYourGuitarSaysWhyAndWhatTheGuitarDoes(
        tuning: GuitarTuning, recordedCapo: Int, guitar: GuitarTuning, capo: Int, reason: String
    ) {
        // Arrange
        let song = SongTuning(tuning: tuning, recordedCapo: recordedCapo)

        // Act
        let said = song.bandsKeyReason(playedIn: guitar, capo: capo)

        // Assert
        #expect(said == reason)
    }

    @Test(arguments: [
        (tuning: GuitarTuning.standard, recordedCapo: 0, guitar: GuitarTuning.standard, capo: 0),
        (tuning: .halfStepDown, recordedCapo: 0, guitar: .halfStepDown, capo: 0),
        (tuning: .dropD, recordedCapo: 0, guitar: .standard, capo: 0),
        (tuning: .standard, recordedCapo: 0, guitar: .standard, capo: 2),
    ])
    func theBandsKeyWithNoShiftOnYourGuitarSaysNothing(
        tuning: GuitarTuning, recordedCapo: Int, guitar: GuitarTuning, capo: Int
    ) {
        // Act
        let said = SongTuning(tuning: tuning, recordedCapo: recordedCapo).bandsKeyReason(
            playedIn: guitar, capo: capo)

        // Assert
        #expect(said == nil)
    }

    @Test func dropAndOpenTuningsCanOnlyBeMatchedByRetuning() {
        // Act & Assert
        #expect(SongTuning(tuning: .dropD).standardShift() == nil)
    }

    /// What the guitar needs to play the band's shapes along with the song
    /// as Key moved it, for a setlist: the band's capo moved with the
    /// song, none below the nut, and standard where Key makes up for the
    /// tuning.
    @Test(arguments: [
        (GuitarTuning.standard, 0, 0, GuitarTuning.standard, 0),
        (.standard, 2, 0, .standard, 2), (.standard, 2, -2, .standard, 0),
        (.halfStepDown, 0, 0, .halfStepDown, 0), (.halfStepDown, 0, 1, .standard, 0),
        (.halfStepDown, 2, -2, .halfStepDown, 0), (.dropD, 0, 3, .dropD, 3),
        (.dropD, 2, -1, .dropD, 1), (.standard, 0, 2, .standard, 2), (.dropD, 0, -1, .dropD, 0),
        (.halfStepDown, 0, 2, .standard, 1), (.halfStepDown, 2, 1, .standard, 2),
    ])
    func theGuitarPlayingAlongIsTheSongsUnlessKeyMakesUpForIt(
        tuning: GuitarTuning, recordedCapo: Int, shift: Int, guitar: GuitarTuning, capo: Int
    ) {
        // Arrange
        let song = SongTuning(tuning: tuning, recordedCapo: recordedCapo)

        // Act
        let needed = song.guitar(playing: KeyShift(semitones: shift))

        // Assert
        #expect(needed.tuning == guitar)
        #expect(needed.capo == capo)
    }

    @Test(arguments: [
        (SongTuning(tuning: .halfStepDown), GuitarTuning.standard, 0, KeyShift.up(1)),
        (SongTuning(recordedCapo: 2), .standard, 0, .down(2)),
        (SongTuning(recordedCapo: 2), .standard, 2, .none),
        (SongTuning(tuning: .halfStepDown), .halfStepDown, 0, .none),
        (SongTuning(tuning: .dropD), .standard, 0, .none),
    ])
    func theBandsKeyIsTheShiftThatMatchesTheGuitar(
        song: SongTuning, guitar: GuitarTuning, capo: Int, shift: KeyShift
    ) {
        // Act
        let bandsKey = song.bandsKeyShift(playedIn: guitar, capo: capo)

        // Assert
        #expect(bandsKey == shift)
    }

    /// The record's part at the band's capo: Key at the band's key for
    /// the guitar, as Shift the Song leaves it, not Key unshifted.
    @Test(arguments: [
        (SongTuning(recordedCapo: 2), GuitarTuning.standard, 2, KeyShift.none, true),
        (SongTuning(tuning: .halfStepDown, recordedCapo: 2), .standard, 2, .up(1), true),
        (SongTuning(tuning: .halfStepDown, recordedCapo: 2), .standard, 2, .none, false),
        (SongTuning(tuning: .halfStepDown, recordedCapo: 2), .halfStepDown, 2, .none, true),
        (SongTuning(recordedCapo: 2), .standard, 2, .up(1), false),
        (SongTuning(recordedCapo: 2), .standard, 3, .none, false),
        (SongTuning(), .standard, 0, .none, false),
    ])
    func theRecordsPartIsPlayedAtTheBandsCapoInTheBandsKey(
        song: SongTuning, guitar: GuitarTuning, capo: Int, shift: KeyShift, plays: Bool
    ) {
        // Act
        let playsIt = song.playsTheRecordsPart(on: guitar, capo: capo, shiftedBy: shift)

        // Assert
        #expect(playsIt == plays)
    }
}
