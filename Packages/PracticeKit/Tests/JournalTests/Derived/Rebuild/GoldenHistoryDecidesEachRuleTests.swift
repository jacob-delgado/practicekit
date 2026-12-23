import Foundation
@_spi(DerivedFactsTesting) import Journal
import PracticeVocabulary
import Testing

/// Each case a fold's rule decides in the golden history decides an
/// output of its own, which the fingerprint hashes: changed alone, as the
/// rule changed would read it, the case moves that output. On a day or a
/// song where a stronger value decided the output, a change to the rule
/// would leave the fingerprint where it was, and people's rows built with
/// the old rule would read as current.
struct GoldenHistoryDecidesEachRuleTests {
    @Test(arguments: EdgeCase.all)
    func changingTheCaseMovesWhatItDecides(_ edgeCase: EdgeCase) {
        // Arrange
        let golden = GoldenInputs.golden
        var changed = golden

        // Act
        edgeCase.change(&changed)

        // Assert
        #expect(edgeCase.decided(changed.folded) != edgeCase.decided(golden.folded))
    }

    @Test func theFoldsGiveEachOutcomeOfTheGoldenHistory() {
        // Arrange
        let golden = GoldenInputs.golden

        // Act
        let folded = golden.folded

        // Assert
        let days = Array(folded.days.songs.values)
        let coldRuns = days.compactMap(\.coldRun)
        #expect(days.contains { $0.coldRanOverAPart })
        #expect(coldRuns.contains { $0.isClean })
        #expect(coldRuns.contains { $0.isGuitarOff })
        #expect(coldRuns.contains { $0.isKeyShifted })
        #expect(coldRuns.contains { $0.isClean != $0.isGuitarOff })
        #expect(coldRuns.contains { $0.isClean != $0.isKeyShifted })
        #expect(coldRuns.contains { $0.isGuitarOff != $0.isKeyShifted })
        #expect(folded.reviews.values.contains { $0.stoppedInARow >= 2 })
    }
}

/// A case a rule decides in the golden history: how to change it alone,
/// as the rule changed would read it, and the output it decides.
struct EdgeCase: Sendable, CustomTestStringConvertible {
    let testDescription: String
    let change: @Sendable (inout GoldenInputs) -> Void
    let decided: @Sendable (GoldenOutputs) -> Decided

    /// An output a case decides.
    enum Decided: Equatable {
        case speed(Double?)
        case overAPart(Bool)
        case coldRun(DayColdRun?)
        case reviews(ReviewFacts?)
    }

    static let all = restarts + coverage + lastSpeeds + coldRuns + reviews

    /// A clean rep with no speed, a speed of 0 and one below restart a run
    /// in a row: held, they'd hold song D's day.
    static let restarts = [(7, "no speed"), (8, "a speed of 0"), (9, "a speed below 0")].map {
        restart(onDay: $0.0, by: $0.1)
    }

    /// Song D's day `day`, where a clean rep with `speed` restarts the
    /// run in a row.
    private static func restart(onDay day: Int, by speed: String) -> EdgeCase {
        EdgeCase(
            testDescription: "a clean rep with \(speed) restarts a run",
            change: { $0.changeReps(ofSongDOn: day) { if $0.speed == nil { $0.songSpeed = 0.8 } } },
            decided: { .speed($0.songD(on: day)?.heldSpeed) })
    }

    /// A section's reps kept without their section are a plain loop's.
    static let coverage = [
        EdgeCase(
            testDescription: "a rep kept without its section is a plain loop's",
            change: { $0.changeReps(ofSongDOn: 10) { $0.coverage = .song } },
            decided: { .speed($0.songD(on: 10)?.heldSpeed) })
    ]

    /// The last speed is an eyes-closed step's only where no other step
    /// has one.
    static let lastSpeeds = [
        EdgeCase(
            testDescription: "an eyes-closed step gives the last speed when alone",
            change: { $0.changeSteps(ofSongDOn: 11, from: .eyesClosed, to: .hearIt) },
            decided: { .speed($0.songD(on: 11)?.lastSpeed) }),
        EdgeCase(
            testDescription: "an eyes-closed step played last gives no last speed",
            change: { $0.changeSteps(ofSongDOn: 12, from: .eyesClosed, to: .song) },
            decided: { .speed($0.songD(on: 12)?.lastSpeed) }),
    ]

    /// What counts as a cold run over a part, which cold run is the day's,
    /// and what counts as Key shifted.
    static let coldRuns = [
        EdgeCase(
            testDescription: "a cold run over a section is over a part",
            change: { $0.changeReps(ofSongDOn: 13) { $0.coverage = .click } },
            decided: { .overAPart($0.songD(on: 13)?.coldRanOverAPart ?? false) }),
        EdgeCase(
            testDescription: "a cold run over a plain loop is over a part",
            change: { $0.changeReps(ofSongDOn: 14) { $0.coverage = .click } },
            decided: { .overAPart($0.songD(on: 14)?.coldRanOverAPart ?? false) }),
        EdgeCase(
            testDescription: "a cold run to the click alone is over no part",
            change: { $0.changeReps(ofSongDOn: 15) { $0.coverage = .loop } },
            decided: { .overAPart($0.songD(on: 15)?.coldRanOverAPart ?? false) }),
        EdgeCase(
            testDescription: "the day's cold run is its first with a speed",
            change: { $0.changeReps(ofSongDOn: 16) { if $0.speed == nil { $0.songSpeed = 0.7 } } },
            decided: { .coldRun($0.songD(on: 16)?.coldRun) }),
        EdgeCase(
            testDescription: "a cold run a semitone down is Key shifted",
            change: { $0.changeReps(ofSongDOn: 16) { $0.keyShiftSemitones = 0 } },
            decided: { .coldRun($0.songD(on: 16)?.coldRun) }),
    ]

    /// What counts as a whole review, how stopped ones count, and from
    /// when.
    static let reviews = [
        EdgeCase(
            testDescription: "a play-through is no whole review",
            change: { $0.changeRuns(of: GoldenHistory.songE) { $0.kind = .review } },
            decided: { .reviews($0.reviews[GoldenHistory.songE]) }),
        EdgeCase(
            testDescription: "a part's review is no whole review",
            change: { $0.changeRuns(of: GoldenHistory.songE) { $0.part = nil } },
            decided: { .reviews($0.reviews[GoldenHistory.songE]) }),
        EdgeCase(
            testDescription: "a review that kept going didn't stop",
            change: {
                $0.changeRuns(of: GoldenHistory.songF) {
                    if $0.miss == .keptGoing { $0.miss = .stopped }
                }
            },
            decided: { .reviews($0.reviews[GoldenHistory.songF]) }),
        EdgeCase(
            testDescription: "stopped reviews count in a row",
            change: { $0.changeRuns(of: GoldenHistory.songG, on: 8) { $0.isClean = true } },
            decided: { .reviews($0.reviews[GoldenHistory.songG]) }),
        EdgeCase(
            testDescription: "a review before the song came into Can play counts for nothing",
            change: { $0.since[GoldenHistory.songH] = .distantPast },
            decided: { .reviews($0.reviews[GoldenHistory.songH]) }),
        EdgeCase(
            testDescription: "a review as the song came into Can play counts",
            change: { $0.since[GoldenHistory.songI]?.addTimeInterval(1) },
            decided: { .reviews($0.reviews[GoldenHistory.songI]) }),
        EdgeCase(
            testDescription: "a song not in Can play counts no review",
            change: { $0.since[GoldenHistory.songB] = .distantPast },
            decided: { .reviews($0.reviews[GoldenHistory.songB]) }),
    ]
}

/// What the folds read of the golden history, as its fingerprint does:
/// its ended sessions, those only a fold reads among them, the runs
/// through kept in them, and when each song came into Can play.
struct GoldenInputs {
    var sessions: [SessionFacts]
    var runs: [RunFacts]
    var since: [SongID: Date]

    static var golden: GoldenInputs {
        let ended = (GoldenHistory.sessions + GoldenHistory.foldOnlySessions)
            .filter { $0.endedAt != nil }
        return GoldenInputs(
            sessions: ended.map { $0.facts(id: UUID()) }, runs: ended.flatMap(\.runs),
            since: Dictionary(
                uniqueKeysWithValues: GoldenHistory.songs.compactMap { song in
                    song.placed.status.canPlay ? (song.id, song.placed.at) : nil
                }))
    }

    /// What the folds give of it.
    var folded: GoldenOutputs {
        let oldestFirst = runs.sorted { $0.playedAt < $1.playedAt }
        return GoldenOutputs(
            days: DaySummaryFold.fold(sessions, runs: runs, inARow: PracticeMethod.cleanInARow),
            reviews: Dictionary(
                uniqueKeysWithValues: GoldenHistory.songs.map { song in
                    let own = oldestFirst.filter { $0.song == song.id }
                    return (
                        song.id,
                        ReviewFold.fromScratch(newestFirst: own.reversed(), since: since[song.id])
                    )
                }))
    }

    /// Changes each rep of song D's session on the golden day `day`.
    mutating func changeReps(ofSongDOn day: Int, _ change: (inout RepFacts) -> Void) {
        for index in sessions.indices where sessions[index].isSongD(on: day) {
            for step in sessions[index].steps.indices {
                for rep in sessions[index].steps[step].reps.indices {
                    change(&sessions[index].steps[step].reps[rep])
                }
            }
        }
    }

    /// Makes each `step` of song D's session on the golden day `day`
    /// `other`.
    mutating func changeSteps(ofSongDOn day: Int, from step: MethodStep, to other: MethodStep) {
        for index in sessions.indices where sessions[index].isSongD(on: day) {
            for kept in sessions[index].steps.indices where sessions[index].steps[kept].step == step
            {
                sessions[index].steps[kept].step = other
            }
        }
    }

    /// Changes each run through of `song`, or only those on the golden
    /// day `day`.
    mutating func changeRuns(
        of song: SongID, on day: Int? = nil, _ change: (inout RunFacts) -> Void
    ) {
        for index in runs.indices where runs[index].song == song {
            guard day.map({ runs[index].day == GoldenDay.number($0) }) ?? true else { continue }
            change(&runs[index])
        }
    }
}

/// What the folds give of the golden history: its day summaries, and
/// each song's whole reviews.
struct GoldenOutputs {
    let days: DaySummaries
    let reviews: [SongID: ReviewFacts]

    /// Song D's summary of the golden day `day`.
    func songD(on day: Int) -> SongDayFacts? {
        days.songs[SongDayKey(song: GoldenHistory.songD, day: GoldenDay.number(day))]
    }
}

/// The golden history's days, counted from its first.
enum GoldenDay {
    /// The day `day` days after the golden history's first.
    static func number(_ day: Int) -> DayNumber {
        DayNumber(GoldenHistory.moment(day: day, hour: 12), in: GoldenHistory.calendar)
    }
}

extension SessionFacts {
    fileprivate func isSongD(on day: Int) -> Bool {
        song == GoldenHistory.songD && self.day == GoldenDay.number(day)
    }
}
