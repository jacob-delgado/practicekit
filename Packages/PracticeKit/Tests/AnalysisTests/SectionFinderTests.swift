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

    /// A 64-second song's sections as found, on whole seconds.
    private static let foundOnSeconds = [
        SectionSuggestion(name: "Verse", start: 0, end: 15),
        SectionSuggestion(name: "Chorus", start: 15, end: 31),
        SectionSuggestion(name: "Verse", start: 31, end: 47),
        SectionSuggestion(name: "Chorus", start: 47, end: 64),
    ]

    /// Beats every half second (120 BPM) from `first` to the song's end,
    /// the second of them and every fourth after struck hardest: from
    /// 0.3, bars start at 0.8, 2.8, 4.8 and on.
    private static func beats(from first: Double) -> (seconds: [Double], strengths: [Double]) {
        let count = Int((64 - first) / 0.5)
        return (
            (0..<count).map { first + Double($0) * 0.5 },
            (0..<count).map { $0 % 4 == 1 ? 1 : 0.3 }
        )
    }

    /// Whether `times` are `expected`, to a millionth of a second.
    private static func near(_ times: [Double], _ expected: [Double]) -> Bool {
        times.count == expected.count && zip(times, expected).allSatisfy { abs($0 - $1) < 1e-6 }
    }

    @Test func edgesFoundOnTheSecondMoveToTheNearestDownbeat() {
        // Arrange
        let beats = Self.beats(from: 0.3)

        // Act
        let snapped = SectionFinder.snapped(
            Self.foundOnSeconds, toBarsOf: beats.seconds, strengths: beats.strengths,
            beatsPerBar: 4)

        // Assert: on the bars struck hardest, the song's ends where they were
        #expect(Self.near(snapped.map(\.start), [0, 14.8, 30.8, 46.8]))
        #expect(Self.near(snapped.map(\.end), [14.8, 30.8, 46.8, 64]))
        #expect(snapped.map(\.name) == Self.foundOnSeconds.map(\.name))
    }

    @Test func anEdgeBeforeTheBeatsStartStaysOnItsSecond() {
        // Arrange: no drums until 20 seconds in
        let beats = Self.beats(from: 20.3)

        // Act
        let snapped = SectionFinder.snapped(
            Self.foundOnSeconds, toBarsOf: beats.seconds, strengths: beats.strengths,
            beatsPerBar: 4)

        // Assert
        #expect(Self.near(snapped.map(\.start), [0, 15, 30.8, 46.8]))
    }

    @Test func withNoBeatsFoundTheEdgesStayOnTheirSeconds() {
        // Act
        let snapped = SectionFinder.snapped(
            Self.foundOnSeconds, toBarsOf: [], strengths: [], beatsPerBar: 4)

        // Assert
        #expect(snapped == Self.foundOnSeconds)
    }
}
