import Foundation
import Testing
import Theory
import Tuner

struct PitchDetectorTests {
    private static let rate = 48_000.0

    /// A plucked-string-like tone: `fundamental` with overtones at the given
    /// levels, decaying.
    private static func string(
        _ hertz: Double, overtones: [Double] = [1, 0.5, 0.3], seconds: Double = 0.1
    )
        -> [Float]
    {
        (0..<Int(seconds * rate)).map { index in
            let time = Double(index) / rate
            let sum = overtones.enumerated().reduce(0.0) { total, overtone in
                total + overtone.element * sin(2 * .pi * hertz * Double(overtone.offset + 1) * time)
            }
            return Float(0.3 * sum * exp(-time * 2))
        }
    }

    @Test(arguments: GuitarTuning.standard.strings.map { $0.hertz(pitchOfA: .standard) })
    func everyOpenStringIsHeardWithinACent(hertz: Double) throws {
        // Act
        let pitch = try #require(PitchDetector.pitch(of: Self.string(hertz), sampleRate: Self.rate))

        // Assert
        #expect(abs(1_200 * log2(pitch.hertz / hertz)) < 1)
        #expect(pitch.clarity > 0.8)
    }

    @Test func aLowEWithAWeakFundamentalIsStillLowE() throws {
        // Arrange: the second overtone louder than the note itself
        let samples = Self.string(82.41, overtones: [0.3, 1, 0.6, 0.3])

        // Act
        let pitch = try #require(PitchDetector.pitch(of: samples, sampleRate: Self.rate))

        // Assert
        #expect(abs(pitch.hertz - 82.41) < 0.5)
    }

    @Test func silenceAndNoiseHaveNoPitch() {
        // Arrange
        let silence = [Float](repeating: 0, count: 4_800)
        var generator = SystemRandomNumberGenerator()
        let noise = (0..<4_800).map { _ in Float.random(in: -0.3...0.3, using: &generator) }

        // Act & Assert
        #expect(PitchDetector.pitch(of: silence, sampleRate: Self.rate) == nil)
        #expect(PitchDetector.pitch(of: noise, sampleRate: Self.rate) == nil)
    }
}

struct TunerReadingTests {
    /// `hertz` moved by `cents`; positive is sharp.
    private static func detuned(_ hertz: Double, cents: Double) -> Double {
        hertz * pow(2, cents / 1_200)
    }

    @Test func aDropDLowStringIsReadAsD() {
        // Act: the low D, 73.42 Hz
        let reading = TunerReading(hertz: 73.42, tuning: .dropD)

        // Assert
        #expect(reading.string?.name == "D")
        #expect(reading.string?.number == 6)
        #expect(abs((reading.string?.hertz(pitchOfA: .standard) ?? 0) - 73.42) < 0.01)
    }

    @Test(arguments: [(2.5, true), (-2.5, true), (4.0, false), (-4.0, false)])
    func inTuneIsWithinThreeCentsOfTheString(cents: Double, isInTune: Bool) {
        // Act: the A string, 110 Hz
        let reading = TunerReading(hertz: Self.detuned(110, cents: cents))

        // Assert
        #expect(reading.isInTune == isInTune)
        #expect(reading.advice == "In tune" || !isInTune)
    }

    @Test func aSharpLowEReadsSharpOnTheLowEString() {
        // Act: 12 cents above E2
        let reading = TunerReading(hertz: Self.detuned(82.41, cents: 12))

        // Assert
        #expect(reading.note == "E" && reading.octave == 2)
        #expect(abs((reading.cents ?? 0) - 12) < 0.2)
        #expect(reading.string?.name == "E")
        #expect(reading.advice == "Sharp: loosen it a little below E, then tighten up to it")
    }

    @Test func aFlatBReadsFlatOnTheBString() {
        // Act: 30 cents below B3
        let reading = TunerReading(hertz: Self.detuned(246.94, cents: -30))

        // Assert
        #expect(reading.string?.name == "B")
        #expect(reading.advice == "Flat: tighten up to B")
    }

    @Test func aLowEFarFlatIsMeasuredFromETheStringItIsTuning() {
        // Act: 54 cents below E2, nearer D♯ than E
        let reading = TunerReading(hertz: Self.detuned(82.41, cents: -54))

        // Assert: still the E string, flat, and the note heard named
        #expect(reading.string?.note == "E")
        #expect(abs((reading.cents ?? 0) + 54) < 0.2)
        #expect(reading.advice == "This is D♯: tighten it up to E")
    }

    @Test func aStringStillInStandardIsNotInTuneForDropD() {
        // Act: the low string at E2 with Drop D chosen
        let reading = TunerReading(hertz: 82.41, tuning: .dropD)

        // Assert
        #expect(reading.string?.note == "D")
        #expect(abs((reading.cents ?? 0) - 200) < 0.2)
        #expect(!reading.isInTune)
        #expect(reading.advice == "This is E: loosen it down to D")
    }

    @Test(arguments: GuitarTuning.standard.strings)
    func aGuitarInStandardIsNotInTuneForEFlatStandard(string: GuitarString) {
        // Act: each string at its standard pitch, E♭ standard chosen
        let reading = TunerReading(
            hertz: string.hertz(pitchOfA: .standard), tuning: .halfStepDown)

        // Assert: a half step sharp of the same string, in flats
        #expect(reading.string?.number == string.number)
        #expect(!reading.isInTune)
        #expect(reading.advice.hasSuffix("loosen it down to \(reading.string?.note ?? "")"))
    }

    @Test func aFlatTuningReadsItsNotesInFlats() {
        // Act: E♭ standard's low string, 77.78 Hz
        let reading = TunerReading(hertz: 77.78, tuning: .halfStepDown)

        // Assert
        #expect(reading.note == "E♭" && reading.octave == 2)
        #expect(reading.string?.note == "E♭")
    }

    @Test func standardTuningReadsInSharps() {
        // Act: the note between D and E, 77.78 Hz
        let reading = TunerReading(hertz: 77.78)

        // Assert
        #expect(reading.note == "D♯")
    }

    @Test func aNoteNearNoStringIsReadWithItsOctaveAndNeverInTune() {
        // Act: A4, a fretted note five frets above the top string
        let reading = TunerReading(hertz: 440)

        // Assert
        #expect(reading.note == "A" && reading.octave == 4)
        #expect(reading.string == nil && reading.cents == nil)
        #expect(!reading.isInTune)
        #expect(reading.advice == "Not close to any string: play one open string")
    }

    @Test(arguments: [(440.0, true), (440.4, true), (442.0, false), (439.0, false)])
    func aPitchOfAIsStandardToTheHertzShown(_ hertz: Double, _ standard: Bool) {
        // Arrange
        let pitch = PitchOfA(hertz: hertz)

        // Act
        let isStandard = pitch.isStandard

        // Assert
        #expect(isStandard == standard)
    }

    @Test(arguments: [(440.0, 440), (440.4, 440), (439.9, 439)])
    func aPitchOfAIsShownInWholeHertz(_ hertz: Double, _ shown: Int) {
        // Arrange
        let pitch = PitchOfA(hertz: hertz)

        // Act
        let shownHertz = pitch.shownHertz

        // Assert
        #expect(shownHertz == shown)
    }

    /// How far a song is moved to sound in tune with a tuner at the pitch.
    @Test(arguments: [(440.0, 0.0), (880.0, 12.0), (442.0, 0.0785)])
    func aPitchOfASitsSemitonesFromTheStandard(_ hertz: Double, _ semitones: Double) {
        // Act
        let moved = PitchOfA(hertz: hertz).semitonesFromStandard

        // Assert
        #expect(abs(moved - semitones) < 0.0001)
    }

    @Test func aStringsPitchMovesWithThePitchOfA() {
        // Act: the A string with A4 at 442 Hz
        let atFourFortyTwo = TunerReading(hertz: 110 * 442 / 440, pitchOfA: PitchOfA(hertz: 442))
        let atFourForty = TunerReading(hertz: 110 * 442 / 440)

        // Assert
        #expect(atFourFortyTwo.isInTune)
        #expect(!atFourForty.isInTune)
    }
}
