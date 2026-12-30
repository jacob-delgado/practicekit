import Analysis
import Audio
import Foundation
import Testing

struct SectionFinderTests {
    private static let rate = 22_050.0

    /// A chord of the given pitches (Hz) held for `seconds`.
    private static func chord(_ pitches: [Double], seconds: Double) -> [Float] {
        (0..<Int(seconds * rate)).map { index in
            let time = Double(index) / rate
            return Float(pitches.reduce(0) { $0 + 0.15 * sin(2 * .pi * $1 * time) })
        }
    }

    private static let cMajor = [261.63, 329.63, 392.00]
    private static let aMinor = [220.00, 261.63, 329.63]
    private static let fMajor = [174.61, 220.00, 261.63]
    private static let gMajor = [196.00, 246.94, 293.66]

    /// Intro, verse, chorus, verse, chorus, outro.
    private static func song() -> AudioSamples {
        let parts: [([Double], Double)] = [
            (cMajor, 8), (aMinor, 16), (fMajor, 16), (aMinor, 16), (fMajor, 16), (gMajor, 8),
        ]
        let samples = parts.flatMap { chord($0.0, seconds: $0.1) }
        return AudioSamples(channels: [samples, samples], sampleRate: rate)
    }

    @Test func aSongIsSplitWhereItsPartsChange() {
        // Act
        let sections = SectionFinder.suggest(for: Self.song())

        // Assert: boundaries within two seconds of 8, 24, 40, 56 and 72
        let starts = sections.map(\.start)
        #expect(starts.count == 6)
        for (found, expected) in zip(starts.dropFirst(), [8.0, 24, 40, 56, 72]) {
            #expect(abs(found - expected) <= 2, "boundary near \(expected), found \(found)")
        }
        #expect(sections.last?.end == 80)
    }

    @Test func partsThatRepeatAreNamedAndLonePartsAtTheEndsToo() {
        // Act
        let names = SectionFinder.suggest(for: Self.song()).map(\.name)

        // Assert
        #expect(names == ["Intro", "Verse", "Chorus", "Verse", "Chorus", "Outro"])
    }

    @Test func aShortClipHasNoSections() {
        // Arrange
        let clip = Self.chord(Self.cMajor, seconds: 10)

        // Act
        let sections = SectionFinder.suggest(
            for: AudioSamples(channels: [clip], sampleRate: Self.rate))

        // Assert
        #expect(sections.isEmpty)
    }

    @Test func aLouderBandMarksTheChorusEvenInTheSameChords() {
        // Arrange: one chord all through; the drums are quiet in the verses
        // and loud in the choruses (verse, chorus, verse, chorus, 16 s each)
        let harmony = Self.chord(Self.aMinor, seconds: 64)
        let drums = (0..<Int(64 * Self.rate)).map { index -> Float in
            let second = Double(index) / Self.rate
            let loud = Int(second / 16) % 2 == 1
            return Float(sin(2 * .pi * 80 * second)) * (loud ? 0.8 : 0.05)
        }
        let song = AudioSamples(channels: [harmony], sampleRate: Self.rate)
        let drumStem = AudioSamples(channels: [drums], sampleRate: Self.rate)

        // Act
        let sections = SectionFinder.suggest(harmony: [song], layers: [drumStem, song])

        // Assert: four parts, the two loud ones alike and the two quiet ones alike
        #expect(sections.count == 4)
        for (found, expected) in zip(sections.dropFirst().map(\.start), [16.0, 32, 48]) {
            #expect(abs(found - expected) <= 2, "boundary near \(expected), found \(found)")
        }
        let names = sections.map(\.name)
        #expect(
            names.count == 4 && names[0] == names[2] && names[1] == names[3] && names[0] != names[1]
        )
    }

    @Test func severalLonePartsMidSongAreNumberedNotAllCalledBridge() {
        // Act
        let names = SectionFinder.name([0, 1, 2, 1, 3, 4])

        // Assert
        #expect(names == ["Intro", "Chorus", "Part 1", "Chorus", "Part 2", "Outro"])
    }
}
