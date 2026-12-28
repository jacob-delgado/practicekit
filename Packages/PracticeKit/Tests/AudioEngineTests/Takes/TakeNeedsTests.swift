import Audio
import AudioEngine
import Foundation
import PracticeVocabulary
import Testing
import Theory
import Tuner

struct TakeNeedsTests {
    /// A recording measured 18 cents flat of A = 440 Hz.
    private static let flat = Semitones(-0.18)

    /// The song at `speed` in `keyShift`, Match Your Tuner `matchesTuner`,
    /// the tuner at `hertz`, its recording 18 cents flat.
    private static func song(
        speed: Double = 1, keyShift: KeyShift = .none, matchesTuner: Bool = true,
        hertz: Double = 440, offset: Semitones? = flat
    ) -> SongPlaying {
        SongPlaying(
            speed: speed, keyShift: keyShift, matchesTuner: matchesTuner,
            tuner: PitchOfA(hertz: hertz), recordingOffset: offset)
    }

    /// A take recorded with the song played as `song`.
    private static func take(recordedAs song: SongPlaying) -> Take {
        Take(samples: [0.1, 0.2], sourceStart: 0, speed: song.speed, pitch: song.pitch)
    }

    @Test func matchYourTunerPullsTheRecordingToTheTunersA() {
        // Arrange
        let song = Self.song(hertz: 442)

        // Act
        let pitch = song.pitch

        // Assert: 18 cents up to A = 440 Hz, and 442 Hz is 7.85 cents more
        #expect(abs(pitch.tuningCorrectionSemitones - 0.2585) < 0.0005)
    }

    @Test(arguments: [
        song(matchesTuner: false), song(offset: nil), song(offset: Semitones(-0.02)),
    ])
    func theRecordingIsLeftWhereNothingMovesIt(song: SongPlaying) {
        // Act
        let pitch = song.pitch

        // Assert: off, not measured, or in tune with the tuner already
        #expect(pitch.tuningCorrectionSemitones == 0)
    }

    @Test func aTakeRecordedAsTheSongPlaysNowPlaysAlong() {
        // Arrange
        let song = Self.song(speed: 0.75, keyShift: .up(2))
        let take = Self.take(recordedAs: song)

        // Act
        let needs = take.needs(toPlayAlongWith: song)

        // Assert
        #expect(take.playsAlong(with: song))
        #expect(needs == nil)
    }

    @Test func aTakeAtAnotherSpeedOrKeyNeedsItsOwn() {
        // Arrange: recorded at full speed in the original Key
        let take = Self.take(recordedAs: Self.song())

        // Act: the Key moved since
        let needs = take.needs(toPlayAlongWith: Self.song(keyShift: .up(2)))

        // Assert
        #expect(needs == .speedAndKey(speed: 1, keyShift: .none))
    }

    @Test func aTakeAtAnotherSpeedAndKeyNeedsBoth() {
        // Arrange
        let take = Self.take(recordedAs: Self.song(speed: 0.75, keyShift: .up(2)))

        // Act
        let needs = take.needs(toPlayAlongWith: Self.song(speed: 0.75))

        // Assert
        #expect(needs == .speedAndKey(speed: 0.75, keyShift: .up(2)))
    }

    @Test func aTakeRecordedUnmovedNeedsMatchYourTunerOff() {
        // Arrange
        let take = Self.take(recordedAs: Self.song(matchesTuner: false))

        // Act
        let needs = take.needs(toPlayAlongWith: Self.song())

        // Assert
        #expect(needs == .matchYourTunerOff)
    }

    @Test func aTakeRecordedPulledToTheTunerNeedsMatchYourTunerOn() {
        // Arrange
        let take = Self.take(recordedAs: Self.song())

        // Act
        let needs = take.needs(toPlayAlongWith: Self.song(matchesTuner: false))

        // Assert
        #expect(needs == .matchYourTunerOn(tuner: nil))
    }

    @Test func aTakeRecordedWithTheTunerElsewhereNeedsItsA() {
        // Arrange
        let take = Self.take(recordedAs: Self.song(hertz: 442))

        // Act
        let needs = take.needs(toPlayAlongWith: Self.song())

        // Assert
        #expect(needs == .tuner(PitchOfA(hertz: 442)))
    }

    @Test func aTakeRecordedWithTheTunerElsewhereAndMatchYourTunerOnNeedsBoth() {
        // Arrange
        let take = Self.take(recordedAs: Self.song(hertz: 432))

        // Act
        let needs = take.needs(toPlayAlongWith: Self.song(matchesTuner: false))

        // Assert
        #expect(needs == .matchYourTunerOn(tuner: PitchOfA(hertz: 432)))
    }

    @Test func aTakeOfARecordingMeasuredFarApartSinceNeedsItsMeasure() {
        // Arrange: 18 cents flat then, imported again 60 cents sharp
        let take = Self.take(recordedAs: Self.song())

        // Act: no tuner's A Settings offers makes that up
        let needs = take.needs(toPlayAlongWith: Self.song(offset: Semitones(0.6)))

        // Assert
        #expect(needs == .tuningAsMeasured)
    }

    /// Each need, and what a held-out take's line says of it.
    private static let saidOfEachNeed: [(TakeNeeds, String)] = [
        (
            TakeNeeds.speedAndKey(speed: 1, keyShift: .none),
            "Silent now: it plays along only at full speed and the original Key, as it was "
                + "recorded."
        ),
        (
            TakeNeeds.speedAndKey(speed: 0.75, keyShift: .up(2)),
            "Silent now: it plays along only at 75% and Key up 2 frets (B minor), as it was "
                + "recorded."
        ),
        (TakeNeeds.matchYourTunerOff, "Silent now: it plays along only with Match Your Tuner off."),
        (
            TakeNeeds.matchYourTunerOn(tuner: nil),
            "Silent now: it plays along only with Match Your Tuner on, as it was recorded."
        ),
        (
            TakeNeeds.matchYourTunerOn(tuner: PitchOfA(hertz: 436)),
            "Silent now: it plays along only with Match Your Tuner on and your tuner at "
                + "A\u{00A0}=\u{00A0}436\u{00A0}Hz (Settings › Advanced), as it was recorded."
        ),
        (
            TakeNeeds.tuner(PitchOfA(hertz: 442)),
            "Silent now: it plays along only with your tuner at A\u{00A0}=\u{00A0}442\u{00A0}Hz "
                + "(Settings › Advanced), as it was recorded."
        ),
        (
            TakeNeeds.tuningAsMeasured,
            "Doesn't play along: the song was imported again since, and its recording is "
                + "tuned apart from the one it was recorded with."
        ),
    ]

    @Test(arguments: saidOfEachNeed)
    func eachNeedIsSaid(needs: TakeNeeds, words: String) {
        // Arrange: a song recorded in A minor
        let aMinor = ModalScale(home: PitchClass(9), mode: .aeolian)

        // Act
        let said = needs.said(recordedIn: aMinor)

        // Assert
        #expect(said == words)
    }
}
