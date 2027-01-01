import Foundation
import PracticeVocabulary
import Testing

/// A song's tempo, its full speed the one a person confirmed or else the
/// one found, and what a speed played at reads as: one rule, so a run is
/// read alike everywhere and anew after every correction.
struct SongTempoTests {
    @Test func fullSpeedIsTheTempoConfirmedElseTheOneFound() {
        // Arrange
        let found = SongTempo(foundBPM: 91.6)
        let confirmed = SongTempo(foundBPM: 91.6, confirmedBPM: 46)

        // Act
        let speeds = (found.bpm, confirmed.bpm)

        // Assert
        #expect(speeds.0 == 91.6)
        #expect(speeds.1 == 46)
        #expect(found.fullSpeedBPM == 92)
        #expect(confirmed.fullSpeedBPM == 46)
        #expect(!found.isConfirmed)
        #expect(confirmed.isConfirmed)
    }

    @Test(arguments: [
        (0.75, 69), (1.0, 92), (1.1, 101), (0.995, 91), (0.999, 91), (0.5, 46),
    ])
    func aSpeedReadsAsABPMRoundedButNeverFullSpeedBelowIt(speed: Double, bpm: Int) {
        // Arrange
        let tempo = SongTempo(foundBPM: 92)

        // Act
        let read = tempo.bpm(atSpeed: speed)

        // Assert
        #expect(read == bpm)
    }

    /// A tempo on a half reads up, where the player stops and a mix's
    /// name gives it: 75% of 118 is 89, a found 74.5 is 75 at full speed.
    @Test func aTempoOnAHalfReadsUp() {
        // Arrange
        let slowed = SongTempo(foundBPM: 118)
        let found = SongTempo(foundBPM: 74.5)

        // Act
        let read = (slowed.bpm(atSpeed: 0.75), found.fullSpeedBPM)

        // Assert
        #expect(read.0 == 89)
        #expect(read.1 == 75)
    }

    /// A speed on a half but for the binary arithmetic that made it reads
    /// as the half does: 35% of 90 is 31.5, though 0.35 × 90 comes out
    /// 31.499999999999996, as the coach's slowing by a share leaves it.
    @Test(arguments: [(90, 0.35, 32), (170, 0.35, 60), (118, 0.7499999999999998, 89)])
    func aSpeedOnAHalfButForBinaryArithmeticReadsUp(fullSpeed: Double, speed: Double, bpm: Int) {
        // Arrange
        let tempo = SongTempo(foundBPM: fullSpeed)

        // Act
        let read = tempo.bpm(atSpeed: speed)

        // Assert
        #expect(read == bpm)
    }

    @Test func aSongWithNoTempoReadsNoBPMButKeepsItsSpeeds() {
        // Arrange
        let tempo = SongTempo()

        // Act
        let read = (tempo.bpm(atSpeed: 0.75), tempo.speed(ofBPM: 69))

        // Assert
        #expect(read.0 == nil)
        #expect(read.1 == nil)
    }

    /// A BPM a person reads, kept as a speed, reads back as that BPM.
    @Test(arguments: [40, 69, 80, 91, 92, 120, 300])
    func aBPMKeptAsASpeedReadsBackAsItself(bpm: Int) throws {
        // Arrange
        let tempo = SongTempo(foundBPM: 120, confirmedBPM: 92)

        // Act
        let speed = try #require(tempo.speed(ofBPM: Double(bpm)))

        // Assert
        #expect(tempo.bpm(atSpeed: speed) == bpm)
    }
}

@Suite struct TempoTargetTests {
    @Test func aRunShownAt80BPMMeetsAGoalShownAt80BPM() throws {
        // Arrange: a goal of 80 BPM on a song at 120.3, kept as a share, and
        // a run a little under that share that reads as 80 BPM too
        let tempo = SongTempo(foundBPM: 120.3)
        let goal = TempoTarget.speed(try #require(tempo.speed(ofBPM: 80)))
        let run = RepTempo.song(speed: 0.665)

        // Act
        let isMet = goal.isReached(by: run, on: tempo)

        // Assert
        #expect(tempo.bpm(atSpeed: 0.665) == 80)
        #expect(isMet)
    }

    @Test func aSlowerRunMissesIt() {
        // Arrange
        let tempo = SongTempo(foundBPM: 120)

        // Act
        let isMet = TempoTarget.speed(0.75).isReached(by: .song(speed: 0.7), on: tempo)

        // Assert
        #expect(!isMet)
    }

    @Test(arguments: [(0.75, true), (0.74, false)])
    func onASongWithNoTempoYetTheSharesAreCompared(played: Double, isMet: Bool) {
        // Act
        let met = TempoTarget.speed(0.75).isReached(by: .song(speed: played), on: SongTempo())

        // Assert
        #expect(met == isMet)
    }

    @Test(arguments: [(80, true), (79, false)])
    func aMetronomeGoalIsMetByItsBPM(played: Int, isMet: Bool) {
        // Act
        let met = TempoTarget.bpm(80).isReached(by: .metronome(bpm: played), on: nil)

        // Assert
        #expect(met == isMet)
    }

    @Test(arguments: [
        (TempoTarget.speed(0.5), RepTempo.metronome(bpm: 200)),
        (TempoTarget.bpm(60), RepTempo.song(speed: 1)),
        (TempoTarget.bpm(60), RepTempo.unmeasured),
    ])
    func aRunOfAnotherKindNeverMeetsIt(goal: TempoTarget, run: RepTempo) {
        // Act
        let met = goal.isReached(by: run, on: SongTempo(foundBPM: 120))

        // Assert
        #expect(!met)
    }
}

/// A run told by its BPM, kept as the journal keeps it.
struct RepTempoPlayedTests {
    @Test func aSongsStepKeepsTheBPMsShareOfFullSpeed() {
        // Act
        let tempo = RepTempo.played(atBPM: 69, by: .song, on: SongTempo(foundBPM: 92))

        // Assert
        #expect(tempo == .song(speed: 0.75))
    }

    @Test func anotherStepKeepsTheMetronomesBPM() {
        // Act
        let tempo = RepTempo.played(atBPM: 80, by: .scale, on: SongTempo(foundBPM: 92))

        // Assert
        #expect(tempo == .metronome(bpm: 80))
    }

    @Test(arguments: [
        (Int?.none, StepKind.song, SongTempo?.some(SongTempo(foundBPM: 92))),
        (nil, .scale, nil), (69, .song, SongTempo()), (69, .song, nil),
    ])
    func withNoBPMOrNoFullSpeedItIsUnmeasured(bpm: Int?, kind: StepKind, tempo: SongTempo?) {
        // Act
        let kept = RepTempo.played(atBPM: bpm, by: kind, on: tempo)

        // Assert
        #expect(kept == .unmeasured)
    }
}

/// A goal typed as a BPM, kept as the journal keeps it.
struct TempoTargetAimedTests {
    @Test(arguments: [PracticeItem.song(SongID(UUID())), .section(id: SectionID())])
    func onASongOrItsPartItIsTheBPMsShareOfFullSpeed(item: PracticeItem) {
        // Act
        let target = TempoTarget.aimed(atBPM: 69, on: item, songTempo: SongTempo(foundBPM: 92))

        // Assert
        #expect(target == .speed(0.75))
    }

    @Test(arguments: [PracticeItem.scale(id: "c-major"), .change(id: "g-c")])
    func onADrillItIsTheMetronomesBPM(item: PracticeItem) {
        // Act
        let target = TempoTarget.aimed(atBPM: 80, on: item, songTempo: SongTempo(foundBPM: 92))

        // Assert
        #expect(target == .bpm(80))
    }

    @Test(arguments: [SongTempo?.none, SongTempo()])
    func onASongWithNoTempoThereIsNone(tempo: SongTempo?) {
        // Act
        let target = TempoTarget.aimed(atBPM: 69, on: .song(SongID(UUID())), songTempo: tempo)

        // Assert
        #expect(target == nil)
    }
}

/// What a tempo goal is typed in: BPM, or a percent of full speed on a
/// song with no tempo yet, the share the journal keeps.
struct TempoGoalUnitTests {
    @Test(arguments: [SongTempo?.none, SongTempo()])
    func aSongWithNoTempoTakesAPercentOfFullSpeed(tempo: SongTempo?) {
        // Act
        let unit = TempoGoalUnit(on: .section(id: SectionID()), songTempo: tempo)

        // Assert
        #expect(unit == .percentOfFullSpeed)
    }

    @Test func aSongWithATempoTakesBPM() {
        // Act
        let unit = TempoGoalUnit(on: .song(SongID(UUID())), songTempo: SongTempo(foundBPM: 92))

        // Assert
        #expect(unit == .bpm)
    }

    @Test(arguments: [PracticeItem.scale(id: "c-major"), .change(id: "g-c")])
    func aDrillTakesItsMetronomesBPM(item: PracticeItem) {
        // Act
        let unit = TempoGoalUnit(on: item, songTempo: nil)

        // Assert
        #expect(unit == .bpm)
    }

    @Test func aPercentOnASongWithNoTempoIsKeptAsItsShare() {
        // Arrange
        let song = PracticeItem.song(SongID(UUID()))
        let unit = TempoGoalUnit(on: song, songTempo: nil)

        // Act
        let target = unit.target(80, on: song, songTempo: nil)

        // Assert
        #expect(target == .speed(0.8))
    }

    @Test func bpmOnASongWithATempoIsKeptAsItsShare() {
        // Arrange
        let song = PracticeItem.song(SongID(UUID()))
        let tempo = SongTempo(foundBPM: 92)
        let unit = TempoGoalUnit(on: song, songTempo: tempo)

        // Act
        let target = unit.target(69, on: song, songTempo: tempo)

        // Assert
        #expect(target == .speed(0.75))
    }

    @Test(arguments: [PracticeItem.scale(id: "c-major"), .change(id: "g-c")])
    func aPercentOnADrillIsNone(item: PracticeItem) {
        // Act
        let target = TempoGoalUnit.percentOfFullSpeed.target(80, on: item, songTempo: nil)

        // Assert
        #expect(target == nil)
    }
}
