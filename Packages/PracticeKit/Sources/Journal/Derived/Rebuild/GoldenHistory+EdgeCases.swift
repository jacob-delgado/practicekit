import Foundation
import PracticeVocabulary

extension GoldenHistory {
    /// Sessions each holding a case a rule decides where nothing stronger
    /// decides the same output: song D's days, each one case of what
    /// restarts a run in a row, of the last speed or of the cold run; and
    /// reviews of songs B and E to I, each song one case of what counts
    /// as a whole review, and how stopped ones count.
    static let edgeCaseSessions = [
        songDSession(
            on: 7, [GoldenStep(.song, reps: inARow(restartedBy: nil, on: 7))],
            reviews: [
                review(songE, on: 7, at: 10.51),
                review(songF, on: 7, at: 10.52, .stopped),
                review(songG, on: 7, at: 10.53),
                review(songH, on: 7, at: 10.54, .stopped),
                review(songB, on: 7, at: 10.55),
            ]),
        songDSession(
            on: 8, [GoldenStep(.song, reps: inARow(restartedBy: 0, on: 8))],
            reviews: [
                review(songE, on: 8, at: 10.51, kind: .playThrough),
                review(songF, on: 8, at: 10.52, .keptGoing),
                review(songG, on: 8, at: 10.53, .stopped),
                review(songI, on: 8, at: songIPlacedHour),
            ]),
        songDSession(
            on: 9, [GoldenStep(.song, reps: inARow(restartedBy: -0.25, on: 9))],
            reviews: [
                review(songE, on: 9, at: 10.51, part: ReviewRun.Part(id: verseE, name: "Verse")),
                review(songG, on: 9, at: 10.53, .stopped),
            ]),
        songDSession(on: 11, [GoldenStep(.eyesClosed, reps: [rep(0.6, on: 11, at: 10.1)])]),
        songDSession(
            on: 12,
            [
                GoldenStep(.song, reps: [rep(0.7, on: 12, at: 10.1)]),
                GoldenStep(.eyesClosed, reps: [rep(0.65, on: 12, at: 10.2)]),
            ]),
        coldRun(on: 13, over: .section, verseD, RepLoop(seconds: 0...10, leeway: 0.5)),
        coldRun(on: 14, over: .loop, nil, RepLoop(seconds: 50...60, leeway: 0.5)),
        coldRun(on: 15, over: .click, nil, nil),
        songDSession(
            on: 16,
            [
                GoldenStep(
                    .coldRun,
                    reps: [
                        rep(nil, on: 16, at: 10.1, clean: false, cold: true),
                        rep(0.75, on: 16, at: 10.2, cold: true, shifted: -1),
                    ])
            ]),
        songDSession(
            on: 17,
            [GoldenStep(.coldRun, reps: [rep(0.7, on: 17, at: 10.1, cold: true, guitarOff: true)])]
        ),
    ]

    /// A day of song D whose only reps are a section's kept without its
    /// section: read as a plain loop, they hold no speed.
    static let orphanAlone = songDSession(
        on: 10,
        [
            GoldenStep(
                .song,
                reps: (0..<5).map {
                    RepFacts(
                        songSpeed: 0.5, isClean: true,
                        playedAt: moment(day: 10, hour: 10.1) + Double($0), coverage: .section)
                })
        ])

    /// The hour song I came into Can play on day 8: the moment of its
    /// review.
    static let songIPlacedHour = 10.54

    /// Clean reps over the whole of song D on `day`, seven in a row but
    /// for the third, at `speed`, which the method doesn't read as one:
    /// it restarts the run, so none of five holds.
    private static func inARow(restartedBy speed: Double?, on day: Int) -> [RepFacts] {
        [0.8, 0.8, speed, 0.8, 0.8, 0.8, 0.8].enumerated().map {
            RepFacts(
                songSpeed: $1, isClean: true, playedAt: moment(day: day, hour: 10.1) + Double($0),
                coverage: .song)
        }
    }

    /// A session of song D on `day`, of `steps`, then `reviews`.
    private static func songDSession(
        on day: Int, _ steps: [GoldenStep], reviews: [GoldenStep] = []
    ) -> GoldenSession {
        GoldenSession(
            startedAt: moment(day: day, hour: 10), song: songD, steps: steps + reviews,
            endedAt: moment(day: day, hour: 11))
    }

    /// A session of song D on `day` whose one cold run, clean, covers
    /// `kind`, over `section` and `loop`.
    private static func coldRun(
        on day: Int, over kind: RepCoverage.Kind, _ section: SectionID?, _ loop: RepLoop?
    ) -> GoldenSession {
        let cold = RepFacts(
            songSpeed: 0.6, isClean: true, isColdRun: true, playedAt: moment(day: day, hour: 10.1),
            coverage: kind, coveredSection: section, loop: loop)
        return songDSession(on: day, [GoldenStep(.coldRun, reps: [cold])])
    }

    /// A rep over the whole song at `speed`, on `day` at `hour`.
    private static func rep(
        _ speed: Double?, on day: Int, at hour: Double, clean: Bool = true, cold: Bool = false,
        guitarOff: Bool = false, shifted: Int = 0
    ) -> RepFacts {
        RepFacts(
            songSpeed: speed, isClean: clean, isColdRun: cold, isGuitarOff: guitarOff,
            keyShiftSemitones: shifted, playedAt: moment(day: day, hour: hour), coverage: .song)
    }

    /// A review of `song` on `day` at `hour`: of `kind` and `part`,
    /// ending `ending`, clean when it ended so.
    private static func review(
        _ song: SongID, on day: Int, at hour: Double, kind: ReviewRun.Kind = .review,
        part: ReviewRun.Part? = nil, _ ending: ReviewRun.Ending = .clean
    ) -> GoldenStep {
        GoldenStep(
            .review, reviewed: song,
            reps: [
                RepFacts(
                    songSpeed: 1, isClean: ending == .clean,
                    playedAt: moment(day: day, hour: hour))
            ],
            rating: ReviewRun.Rating(kind: kind, part: part, ending: ending))
    }
}
