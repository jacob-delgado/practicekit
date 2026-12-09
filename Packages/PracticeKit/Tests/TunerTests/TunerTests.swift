import Foundation
import Testing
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

    @Test(arguments: GuitarString.standard.map(\.hertz))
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
    @Test func aDropDLowStringIsReadAsD() {
        // Arrange: Drop D's strings, low first
        let dropD = GuitarString.tuning(
            midi: [38, 45, 50, 55, 59, 64], names: ["D", "A", "D", "G", "B", "E"])

        // Act: the low D, 73.42 Hz
        let reading = TunerReading(hertz: 73.42, strings: dropD)

        // Assert
        #expect(reading.string.name == "D")
        #expect(abs(reading.string.hertz - 73.42) < 0.01)
        #expect(dropD.last?.name == "e")
    }

    @Test func aIsA4AndInTune() {
        // Act
        let reading = TunerReading(hertz: 440)

        // Assert
        #expect(reading.note == "A" && reading.octave == 4)
        #expect(reading.isInTune && reading.advice == "In tune")
    }

    @Test(arguments: [(2.5, true), (-2.5, true), (4.0, false), (-4.0, false)])
    func inTuneIsWithinThreeCents(cents: Double, isInTune: Bool) {
        // Act
        let reading = TunerReading(hertz: 440 * pow(2, cents / 1_200))

        // Assert
        #expect(reading.isInTune == isInTune)
    }

    @Test func aSharpLowEReadsSharpOnTheLowEString() {
        // Act: 12 cents above E2
        let reading = TunerReading(hertz: 82.41 * pow(2, 12.0 / 1_200))

        // Assert
        #expect(reading.note == "E" && reading.octave == 2)
        #expect(abs(reading.cents - 12) < 0.2)
        #expect(reading.string.name == "E")
        #expect(reading.advice == "Sharp: loosen below the note, then tune up to it")
    }

    @Test func aFlatBReadsFlatOnTheBString() {
        // Act: 30 cents below B3
        let reading = TunerReading(hertz: 246.94 * pow(2, -30.0 / 1_200))

        // Assert
        #expect(reading.string.name == "B")
        #expect(reading.advice == "Flat: tune up to the note")
    }

    @Test func aFlatTuningReadsItsNotesInFlats() {
        // Arrange: E♭ standard, spelled as it is written
        let eFlatStandard = GuitarString.tuning(
            midi: [39, 44, 49, 54, 58, 63], names: ["E♭", "A♭", "D♭", "G♭", "B♭", "E♭"])

        // Act: its low string, 77.78 Hz
        let reading = TunerReading(hertz: 77.78, strings: eFlatStandard)

        // Assert
        #expect(reading.note == "E♭" && reading.octave == 2)
    }

    @Test func standardTuningReadsInSharps() {
        // Act: the note between D and E, 77.78 Hz
        let reading = TunerReading(hertz: 77.78)

        // Assert
        #expect(reading.note == "D♯")
    }

    @Test func anotherReferencePitchMovesEveryNote() {
        // Act: 442 Hz is in tune when A is 442
        let reading = TunerReading(hertz: 442, reference: 442)

        // Assert
        #expect(reading.isInTune)
    }
}
