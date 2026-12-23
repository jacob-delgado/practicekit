import Foundation
import PracticeVocabulary

extension GoldenHistory {
    /// Its sessions, oldest first, each a write can keep as it is: the
    /// last under way.
    public static let sessions =
        [
            everyCombination, partsAndOtherSteps, acrossMidnight, tuneOnly, onNoSong,
            loopsAndReviews, reviewsAndMisses,
        ] + edgeCaseSessions + [underWay]

    /// Sessions holding what no write keeps, which a fold still reads: a
    /// rep that said nothing of what it covered, in a step on the whole
    /// song and in one on a part, and a section's rep kept without its
    /// section, beside others and alone on a day.
    public static let foldOnlySessions = [
        GoldenSession(
            startedAt: moment(day: 6, hour: 10), song: songA,
            steps: [
                GoldenStep(
                    .song, reps: held(at: [0.88, 0.9, 0.88, 0.9, 0.88], from: (6, 10.1), .none)),
                GoldenStep(
                    .partMissedMost, part: verse,
                    reps: held(at: [0.66, 0.66, 0.7, 0.66, 0.66], from: (6, 10.2), .none)),
                GoldenStep(
                    .song, reps: held(at: [0.5, 0.5, 0.5, 0.5, 0.5], from: (6, 10.3), .orphan)),
            ],
            endedAt: moment(day: 6, hour: 10.5)),
        orphanAlone,
    ]

    /// Every step that plays the session's song, each with every coverage
    /// played cold and warm, clean and not, the guitar on and off, Key
    /// shifted and not, then held over the whole song and the verse; a
    /// clean rep with no speed, one at 0 and one below in a run in a row.
    private static let everyCombination = GoldenSession(
        startedAt: moment(day: 0, hour: 10), song: songA,
        steps: [
            GoldenStep(.tune, reps: []),
            GoldenStep(
                .warmUp,
                reps: [
                    RepFacts(
                        metronomeBPM: 80, isClean: true, playedAt: moment(day: 0, hour: 10.01)),
                    RepFacts(
                        isClean: true, playedAt: moment(day: 0, hour: 10.02), coverage: .click),
                ]),
        ]
            + [MethodStep.coldRun, .song, .putBackTogether, .partMissedMost, .eyesClosed]
            .enumerated()
            .map { index, step in
                GoldenStep(
                    step,
                    reps: combinations(from: moment(day: 0, hour: 10.1 + Double(index) * 0.1))
                        + held(
                            at: [0.9, 0.95, 1, 1, 0.92],
                            from: (0, 10.15 + Double(index) * 0.1), .wholeSong)
                        + held(
                            at: [0.7, 0.7, 0.75, 0.7, 0.7],
                            from: (0, 10.16 + Double(index) * 0.1), .verse))
            }
            + [
                GoldenStep(
                    .song,
                    reps: [0.8, nil, 0.8, 0, 0.8, -0.25, 0.8, 0.8, 0.8, 0.8, 0.8].enumerated().map {
                        RepFacts(
                            songSpeed: $1, isClean: true,
                            playedAt: moment(day: 0, hour: 10.7) + Double($0), coverage: .song)
                    }),
                GoldenStep(
                    .review, reviewed: songC,
                    reps: [
                        RepFacts(songSpeed: 1, isClean: true, playedAt: moment(day: 0, hour: 10.8))
                    ],
                    rating: ReviewRun.Rating(kind: .review, ending: .clean)),
            ],
        endedAt: moment(day: 0, hour: 10.9))

    /// Steps on a part, and every step that doesn't play the session's
    /// song; a review of the session's own song that stopped.
    private static let partsAndOtherSteps = GoldenSession(
        startedAt: moment(day: 0, hour: 14), song: songA,
        steps: [
            GoldenStep(
                .coldRun,
                reps: [
                    RepFacts(
                        songSpeed: 0.85, isClean: true, isColdRun: true,
                        playedAt: moment(day: 0, hour: 14.01), coverage: .song)
                ]),
            GoldenStep(
                .putBackTogether, part: chorus,
                reps: held(at: [0.75, 0.75, 0.75, 0.8, 0.75], from: (0, 14.1), .chorus)),
            GoldenStep(
                .hearIt,
                reps: [
                    RepFacts(songSpeed: 0.8, isClean: true, playedAt: moment(day: 0, hour: 14.2))
                ]),
            GoldenStep(
                .scale,
                reps: [
                    RepFacts(metronomeBPM: 90, isClean: true, playedAt: moment(day: 0, hour: 14.3))
                ]),
            GoldenStep(
                .scaleFromMemory,
                reps: [
                    RepFacts(metronomeBPM: 70, isClean: false, playedAt: moment(day: 0, hour: 14.4))
                ]),
            GoldenStep(
                .chordChanges,
                reps: [
                    RepFacts(
                        metronomeBPM: 60, isClean: true, playedAt: moment(day: 0, hour: 14.5),
                        coverage: .loop, loop: elsewhere)
                ]),
            GoldenStep(.rest, reps: []),
            GoldenStep(
                .review, reviewed: songA,
                reps: [
                    RepFacts(songSpeed: 0.9, isClean: false, playedAt: moment(day: 0, hour: 14.6))
                ],
                rating: ReviewRun.Rating(kind: .review, ending: .stopped)),
        ],
        endedAt: moment(day: 0, hour: 14.9))

    /// A session begun before midnight and played past it, counting for
    /// the day it began; a play-through of another song.
    private static let acrossMidnight = GoldenSession(
        startedAt: moment(day: 1, hour: 23.8), song: songA,
        steps: [
            GoldenStep(
                .song, reps: held(at: [0.95, 0.95, 0.95, 0.95, 0.95], from: (1, 23.9), .wholeSong)),
            GoldenStep(
                .song, reps: held(at: [0.97, 0.97, 0.97, 0.97, 0.97], from: (2, 0.05), .wholeSong)),
            GoldenStep(
                .review, reviewed: songC,
                reps: [RepFacts(songSpeed: 1, isClean: true, playedAt: moment(day: 2, hour: 0.2))],
                rating: ReviewRun.Rating(kind: .playThrough, ending: .clean)),
        ],
        endedAt: moment(day: 2, hour: 0.3))

    /// A sitting that only tuned.
    private static let tuneOnly = GoldenSession(
        startedAt: moment(day: 2, hour: 9), song: songA, steps: [GoldenStep(.tune, reps: [])],
        endedAt: moment(day: 2, hour: 9.1))

    /// A session on no song: a scale to the metronome.
    private static let onNoSong = GoldenSession(
        startedAt: moment(day: 2, hour: 11), song: nil,
        steps: [
            GoldenStep(
                .scale,
                reps: [
                    RepFacts(
                        metronomeBPM: 100, isClean: true, playedAt: moment(day: 2, hour: 11.1)),
                    RepFacts(isClean: true, playedAt: moment(day: 2, hour: 11.2)),
                ])
        ],
        endedAt: moment(day: 2, hour: 11.3))

    /// Reps over a loop later saved as a section, which mark them as its;
    /// a review of a part of another song, and one of the whole that kept
    /// going.
    private static let loopsAndReviews = GoldenSession(
        startedAt: moment(day: 3, hour: 10), song: songB,
        steps: [
            GoldenStep(.song, reps: held(at: [0.6, 0.6, 0.62, 0.6, 0.6], from: (3, 10.1), .solo)),
            GoldenStep(
                .review, reviewed: songA,
                reps: [
                    RepFacts(songSpeed: 0.9, isClean: true, playedAt: moment(day: 3, hour: 10.2))
                ],
                rating: ReviewRun.Rating(
                    kind: .review, part: ReviewRun.Part(id: verse, name: "Verse"), ending: .clean)),
            GoldenStep(
                .review, reviewed: songA,
                reps: [
                    RepFacts(songSpeed: 0.9, isClean: false, playedAt: moment(day: 3, hour: 10.3))
                ],
                rating: ReviewRun.Rating(kind: .review, ending: .keptGoing)),
        ],
        endedAt: moment(day: 3, hour: 10.5))

    /// Reviews of the song's own and another that stopped, and warm reps
    /// that missed.
    private static let reviewsAndMisses = GoldenSession(
        startedAt: moment(day: 4, hour: 10), song: songA,
        steps: [
            GoldenStep(
                .review, reviewed: songA,
                reps: [RepFacts(songSpeed: 1, isClean: true, playedAt: moment(day: 4, hour: 10.1))],
                rating: ReviewRun.Rating(kind: .review, ending: .clean)),
            GoldenStep(
                .review, reviewed: songC,
                reps: [
                    RepFacts(songSpeed: 1, isClean: false, playedAt: moment(day: 4, hour: 10.2))
                ],
                rating: ReviewRun.Rating(kind: .review, ending: .stopped)),
            GoldenStep(
                .song,
                reps: [false, true, false].enumerated().map {
                    RepFacts(
                        songSpeed: 0.7, isClean: $1,
                        playedAt: moment(day: 4, hour: 10.3) + Double($0),
                        coverage: .song)
                }),
        ],
        endedAt: moment(day: 4, hour: 10.5))

    /// A session still under way, which no fold reads.
    private static let underWay = GoldenSession(
        startedAt: moment(day: 18, hour: 10), song: songA,
        steps: [
            GoldenStep(.song, reps: held(at: [1, 1, 1, 1, 1], from: (18, 10.1), .wholeSong)),
            GoldenStep(
                .review, reviewed: songC,
                reps: [
                    RepFacts(songSpeed: 1, isClean: true, playedAt: moment(day: 18, hour: 10.2))
                ],
                rating: ReviewRun.Rating(kind: .review, ending: .clean)),
        ],
        endedAt: nil)

    /// A loop over a passage that is no section.
    private static let elsewhere = RepLoop(seconds: 50...60, leeway: 0.5)

    /// Every coverage, cold and warm, clean and not, the guitar on and
    /// off, Key shifted and not, a second apart from `start`, each at a
    /// speed of its own.
    private static func combinations(from start: Date) -> [RepFacts] {
        let flags = [false, true]
        var reps: [RepFacts] = []
        for over in [Over.wholeSong, .verse, .elsewhere, .click] {
            for cold in flags {
                for clean in flags {
                    for guitarOff in flags {
                        for shifted in flags {
                            reps.append(
                                over.rep(
                                    RepFacts(
                                        songSpeed: 0.5 + Double(reps.count) * 0.0125,
                                        isClean: clean, isColdRun: cold, isGuitarOff: guitarOff,
                                        keyShiftSemitones: shifted ? 2 : 0,
                                        playedAt: start + Double(reps.count), coverage: nil)))
                        }
                    }
                }
            }
        }
        return reps
    }

    /// Clean warm reps at `speeds`, in a row a second apart from the hour
    /// `start` names, over `over`.
    private static func held(
        at speeds: [Double], from start: (day: Int, hour: Double), _ over: Over
    ) -> [RepFacts] {
        speeds.enumerated().map { index, speed in
            over.rep(
                RepFacts(
                    songSpeed: speed, isClean: true,
                    playedAt: moment(day: start.day, hour: start.hour) + Double(index)))
        }
    }

    /// What a rep of the golden history covered, as kept.
    private enum Over {
        case wholeSong, verse, chorus, solo, elsewhere, click
        /// Kept with no coverage: a fold reads its step's part.
        case none
        /// Kept as a section's, the section gone.
        case orphan

        /// `rep` with its coverage, its section and its loop, as kept.
        func rep(_ rep: RepFacts) -> RepFacts {
            var covered = rep
            switch self {
            case .wholeSong: covered.coverage = .song
            case .verse:
                covered.cover(.section, GoldenHistory.verse, RepLoop(seconds: 0...10, leeway: 0.5))
            case .chorus:
                covered.cover(
                    .section, GoldenHistory.chorus, RepLoop(seconds: 10...20, leeway: 0.5))
            case .solo:
                covered.cover(.section, GoldenHistory.solo, RepLoop(seconds: 30...40, leeway: 0.5))
            case .elsewhere: covered.cover(.loop, nil, GoldenHistory.elsewhere)
            case .click: covered.coverage = .click
            case .none: covered.coverage = nil
            case .orphan: covered.coverage = .section
            }
            return covered
        }
    }
}

extension RepFacts {
    /// Covers `kind`, over `section`, played over `loop`.
    fileprivate mutating func cover(
        _ kind: RepCoverage.Kind, _ section: SectionID?, _ loop: RepLoop
    ) {
        coverage = kind
        coveredSection = section
        self.loop = loop
    }
}

/// A session of the golden history, as kept.
@_spi(DerivedFactsTesting)
public struct GoldenSession: Sendable {
    /// When it started.
    public let startedAt: Date
    /// Its song; nil for one on no song.
    public let song: SongID?
    /// Its steps, in order.
    public let steps: [GoldenStep]
    /// When it ended; nil for one under way.
    public let endedAt: Date?

    /// The day it counts for, where it began.
    public var day: DayNumber { DayNumber(startedAt, in: GoldenHistory.calendar) }
}

/// A step of a session of the golden history, as kept.
@_spi(DerivedFactsTesting)
public struct GoldenStep: Sendable {
    /// The step of the method.
    public let step: MethodStep
    /// The section it works on; nil for the whole song, or none.
    public let part: SectionID?
    /// The song a review reviews.
    public let reviewed: SongID?
    /// Its reps, in the order played.
    public let reps: [RepFacts]
    /// How a review's run through, its first rep, was rated.
    public let rating: ReviewRun.Rating?

    init(
        _ step: MethodStep, part: SectionID? = nil, reviewed: SongID? = nil, reps: [RepFacts],
        rating: ReviewRun.Rating? = nil
    ) {
        self.step = step
        self.part = part
        self.reviewed = reviewed
        self.reps = reps
        self.rating = rating
    }
}
