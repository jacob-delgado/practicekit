import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The method's held runs over stored values: each run of clean warm
/// reps in a row held at its slowest, a miss or a clean rep with no
/// speed starting it again, read as BPM after on any song's tempo.
struct HeldRunsTests {
    /// 2026-12-07 00:00 UTC.
    private static let monday = Date(timeIntervalSince1970: 1_796_601_600)

    /// A clean warm rep at `speed` as stored, on `day`.
    private static func rep(_ speed: Double?, clean: Bool = true, cold: Bool = false) -> RepFacts {
        RepFacts(songSpeed: speed, isClean: clean, isColdRun: cold, playedAt: monday, day: monday)
    }

    @Test(arguments: [nil, 0, -0.5] as [Double?])
    func aCleanRepWithNoSpeedStartsTheRunAgain(noSpeed: Double?) {
        // Arrange: four clean at 0.9, one clean with no speed, one at 0.9
        let reps =
            Array(repeating: Self.rep(0.9), count: 4) + [Self.rep(noSpeed), Self.rep(0.9)]

        // Act
        let held = HeldRuns.held(of: reps, inARow: 5, tempo: \.speed)

        // Assert: no five in a row held anything
        #expect(held.isEmpty)
    }

    @Test func aRunIsHeldAtItsSlowestTheColdRunAside() {
        // Arrange: a clean cold run at 1.2, then 0.6 0.7 0.8 0.9 1.0 clean
        let reps = [Self.rep(1.2, cold: true)] + [0.6, 0.7, 0.8, 0.9, 1.0].map { Self.rep($0) }

        // Act
        let held = HeldRuns.held(of: reps, inARow: 5, tempo: \.speed)

        // Assert
        #expect(held.map(\.tempo) == [0.6])
        #expect(held.map(\.day) == [Self.monday])
    }

    @Test(arguments: [92.6, 100, 184, 61.4])
    func heldSpeedsReadAsBPMAreTheHeldTempos(foundBPM: Double) {
        // Arrange: 60 seeded histories of reps on the song, each kind of
        // rep among them: missed, cold, unmeasured, stored at 0 or below
        let tempo = SongTempo(foundBPM: foundBPM)
        let histories = (0..<60).map { Self.history(seed: UInt64($0)) }

        // Act
        let read = histories.map { reps in
            Self.dayMaxima(
                HeldRuns.held(of: reps, inARow: 5, tempo: \.speed).compactMap { held in
                    tempo.bpm(atSpeed: held.tempo).map { (held.day, $0) }
                })
        }

        // Assert: the same as each rep's BPM held in a row, by day
        #expect(read == histories.map { Self.heldByBPM($0, on: tempo) })
    }

    @Test func aStepPassesOnItsCleanWarmRepsInARowTheColdRunAside() {
        // Arrange: a clean cold run, four clean, a miss, five clean
        let reps =
            [Self.rep(1, cold: true)] + Array(repeating: Self.rep(1), count: 4)
            + [Self.rep(1, clean: false)] + Array(repeating: Self.rep(1), count: 5)

        // Act
        let passed = [5, 10, 11].map { StepFacts(step: .song, reps: Array(reps.prefix($0))) }
            .map { $0.passed(inARow: 5) }

        // Assert: only once the fifth clean warm rep in a row comes
        #expect(passed == [false, false, true])
    }

    /// Reps over three days, as seed `seed` makes them.
    private static func history(seed: UInt64) -> [RepFacts] {
        var random = SplitMix(state: seed)
        let speeds: [Double?] = [nil, 0, -0.2, 0.5, 0.74, 0.8, 0.91, 0.995, 1, 1.05, 1.3]
        return (0..<120).map { index in
            let day = monday + Double(index / 40) * 86_400
            return RepFacts(
                songSpeed: speeds[Int(random.next() % UInt64(speeds.count))],
                isClean: random.next() % 5 != 0, isColdRun: random.next() % 13 == 0,
                playedAt: day + Double(index), day: day)
        }
    }

    /// Each day's fastest run of five clean warm reps in a row, each read
    /// as BPM on `tempo` first: a rep with none starts the count again.
    private static func heldByBPM(_ reps: [RepFacts], on tempo: SongTempo) -> [Date: Int] {
        var run: [Int] = []
        var held: [(Date, Int)] = []
        for rep in reps where !rep.isColdRun {
            guard rep.isClean, let bpm = rep.songSpeed.flatMap({ tempo.bpm(atSpeed: $0) }) else {
                run = []
                continue
            }
            run = Array((run + [bpm]).suffix(5))
            if run.count == 5, let slowest = run.min() { held.append((rep.day, slowest)) }
        }
        return dayMaxima(held)
    }

    private static func dayMaxima(_ held: [(Date, Int)]) -> [Date: Int] {
        Dictionary(held, uniquingKeysWith: max)
    }

    private struct SplitMix: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            return mixed ^ (mixed >> 31)
        }
    }
}
