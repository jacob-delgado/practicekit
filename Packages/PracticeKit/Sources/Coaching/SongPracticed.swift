import Foundation
import Journal
import Practice
import PracticeVocabulary

/// A song's practice before a session: each day's tempo held for clean
/// runs in a row, and each day's cold run; the tempo it was last played
/// at; and, for a review's song, how its last reviews went.
public struct SongPracticed: Equatable, Sendable {
    /// Each day's tempo held for clean runs in a row, oldest first.
    public var held: [DayTempo]
    /// Each day's cold run of the whole song, oldest first.
    public var coldRuns: [ColdRunPoint]
    /// The tempo it was last played at, in its own step.
    public var lastTempoBPM: Int?
    /// How many of its latest reviews stopped before the end, in a row;
    /// read only for a review's song.
    public var reviewsStoppedInARow: Int
    /// The part its last review's run slipped in, by its identity; read
    /// only for a review's song.
    public var lastSlippedPartID: SectionID?
    /// The one part its last review played, by its identity; nil when it
    /// played the whole song. Read only for a review's song.
    public var lastReviewedPartID: SectionID?

    /// A song held at `held` on each day, cold run `coldRuns`, last played
    /// at `lastTempoBPM`, and, as a review's song, whose reviews stopped
    /// `reviewsStoppedInARow` times in a row, the last slipping in the part
    /// `lastSlippedPartID` and playing `lastReviewedPartID`. With nothing
    /// said, a song never practiced.
    public init(
        held: [DayTempo] = [], coldRuns: [ColdRunPoint] = [], lastTempoBPM: Int? = nil,
        reviewsStoppedInARow: Int = 0, lastSlippedPartID: SectionID? = nil,
        lastReviewedPartID: SectionID? = nil
    ) {
        self.held = held
        self.coldRuns = coldRuns
        self.lastTempoBPM = lastTempoBPM
        self.reviewsStoppedInARow = reviewsStoppedInARow
        self.lastSlippedPartID = lastSlippedPartID
        self.lastReviewedPartID = lastReviewedPartID
    }

    /// The tempo it was left off at on `today`
    /// (``Practice/PracticeProgress/leftOffBPM(held:lastPlayedBPM:today:calendar:)``):
    /// the last it held clean in a row in the recent days, or else the
    /// last it was played at.
    public func leftOffBPM(on today: Date, calendar: Calendar = .current) -> Int? {
        PracticeProgress.leftOffBPM(
            held: held.map { ($0.day, $0.bpm) }, lastPlayedBPM: lastTempoBPM, today: today,
            calendar: calendar)
    }

    /// The tempo its cold run of the whole song on `today` asks for, at
    /// its full speed of `fullSpeedBPM`: where it was left off, the last
    /// it held in the recent days, never one only played, as the cold run
    /// tests what holds (``leftOffBPM(on:calendar:)`` falls back on the
    /// last played). Nil once it held full speed on any day, as the cold
    /// run then asks for full speed, even after a slower day; and nil
    /// when it held no tempo lately.
    public func coldRunBPM(
        fullSpeedBPM: Int, on today: Date, calendar: Calendar = .current
    ) -> Int? {
        guard held.allSatisfy({ $0.bpm < fullSpeedBPM }) else { return nil }
        return heldLately(on: today, calendar: calendar)
    }

    /// A cold run of the whole song on `today` played as `played`, when
    /// it was slower than the tempo the song was last held at in the
    /// recent days, and under its full speed, which a run past it asks
    /// for; nil otherwise.
    public func slowerThanLeftOff(
        _ played: HowPlayed, on today: Date, calendar: Calendar = .current
    ) -> SlowerThanLeftOff? {
        guard played.covering == .wholeSong, let bpm = played.tempoBPM,
            let leftOff = heldLately(on: today, calendar: calendar), bpm < leftOff,
            bpm < played.fullSpeedBPM ?? .max
        else { return nil }
        return SlowerThanLeftOff(bpm: bpm, leftOffBPM: leftOff)
    }

    /// Where it was left off on `today` by the tempos it held alone.
    private func heldLately(on today: Date, calendar: Calendar) -> Int? {
        PracticeProgress.leftOffBPM(
            held: held.map { ($0.day, $0.bpm) }, lastPlayedBPM: nil, today: today,
            calendar: calendar)
    }
}

/// A cold run of the whole song slower than where the song was left off:
/// it didn't test that tempo.
public struct SlowerThanLeftOff: Equatable, Sendable {
    /// The cold run's tempo.
    public let bpm: Int
    /// The tempo the song was left off at.
    public let leftOffBPM: Int

    /// A cold run at `bpm` of a song left off at `leftOffBPM`.
    public init(bpm: Int, leftOffBPM: Int) {
        self.bpm = bpm
        self.leftOffBPM = leftOffBPM
    }

    /// "you left off at 120 BPM", said after how it was played, as a
    /// clean cold run well under the last day's would otherwise read as a
    /// success; "about 120 BPM" while the song's tempo is estimated, as
    /// `certainty` says.
    public func leftOff(_ certainty: TempoCertainty) -> String {
        "you left off at \(certainty.said(leftOffBPM))"
    }

    /// Where the reps go from there, after the cold run went `rep`:
    /// clean, it didn't test the tempo left off at, so they start at its
    /// tempo and go on to that ("It didn't test that tempo: start your reps
    /// at 114, then 120."); missed, they work back up ("Work back up from
    /// 114.").
    public func reps(after rep: Rep) -> String {
        switch rep {
        case .clean: "It didn't test that tempo: start your reps at \(bpm), then \(leftOffBPM)."
        case .miss: "Work back up from \(bpm)."
        }
    }
}

/// How a step's first run went, as the coach says it: "Cold run: clean at
/// 72 of 92 BPM", a later sitting's "First run: …", or a review's "Once
/// through: …"; a cold run slower than where the song was left off says
/// that tempo, and where the reps go from there.
public struct FirstRunSaid: Equatable, Sendable {
    /// Which first run it was.
    public enum Run: Equatable, Sendable {
        /// The day's first run of the song, before any practice.
        case coldRun
        /// A review's run through.
        case onceThrough
        /// A later sitting's first run.
        case firstRun

        /// What the line calls it.
        var label: String {
            switch self {
            case .coldRun: "Cold run"
            case .onceThrough: "Once through"
            case .firstRun: "First run"
            }
        }
    }

    /// How it went.
    public let rep: Rep
    /// How it was played.
    public let played: HowPlayed
    /// Which first run it was.
    public let run: Run
    /// A cold run's tempo against where the song was left off, when slower.
    public let slower: SlowerThanLeftOff?

    /// `rep`, played as `played`, the step's `run`, slower than where the
    /// song was left off by `slower`.
    public init(_ rep: Rep, played: HowPlayed, as run: Run, slower: SlowerThanLeftOff?) {
        self.rep = rep
        self.played = played
        self.run = run
        self.slower = slower
    }

    /// How it went, as played: "clean at 64 of 92 BPM; you left off at 70
    /// BPM".
    public var said: String {
        let words = played.said(rep)
        return slower.map { "\(words); \($0.leftOff(played.tempoCertainty))" } ?? words
    }

    /// The line under the step: "Cold run: clean at 64 of 92 BPM; you
    /// left off at 70 BPM. Work back up from 64."
    public var line: String {
        let line = "\(run.label): \(said)"
        return slower.map { "\(line). \($0.reps(after: rep))" } ?? line
    }
}

/// What the day's cold run did toward playing the song alone.
public enum ColdRunMilestone: Equatable, Sendable {
    /// A day of the cold run played alone at full speed: `day` of
    /// `needed`.
    case day(Int, of: Int)
    /// The last of those `days`: the person can play the song.
    case songLearned(days: Int)

    /// What a clean cold run of the whole song, played as `played`, did
    /// for a song at `stage`, of the `needed` days it takes: played alone
    /// (``HowPlayed/triesAlone``) once the song held full speed, a day, or
    /// the last. Nil for one that didn't try alone, and before the song
    /// held full speed.
    public init?(cleanColdRun played: HowPlayed, at stage: FullSpeedStage?, needed: Int) {
        guard case .atFullSpeed(_, let days) = stage, played.triesAlone else { return nil }
        self = days + 1 >= needed ? .songLearned(days: needed) : .day(days + 1, of: needed)
    }

    /// What the coach says of it right after the clean cold run of
    /// `song`, as the count after it starts at none: "Day 1 of 2 counted.
    /// A clean cold run on another day, the first time you play it that
    /// day, and you can play Harbor Road.", "Day 2 of 2: you can play
    /// Harbor Road now."
    public func said(playing song: String) -> String {
        switch self {
        case .day(let day, let needed):
            let left = Self.stillToPlay(days: needed - day, of: needed)
            return Self.counted(day: day, of: needed) + " "
                + left.prefix(1).uppercased() + left.dropFirst()
                + ", and you can play \(song)."
        case .songLearned(let days): return "Day \(days) of \(days): you can play \(song) now."
        }
    }

    /// A day counted, as both the coach and Progress say it: "Day 1 of 2
    /// counted."
    public static func counted(day: Int, of needed: Int) -> String {
        "Day \(day) of \(needed) counted."
    }

    /// The `days` of a clean cold run still to play of the `needed`, as
    /// both the coach and Progress say them, each with what makes it the
    /// cold run, which praise for the last day otherwise drops: a clean
    /// run after a warm-up on Play counts for nothing. "a clean cold run
    /// on another day, the first time you play it that day"; "more days"
    /// only once one counted.
    public static func stillToPlay(days: Int, of needed: Int) -> String {
        let each = "each the first time you play it that day"
        return switch days {
        case 1: "a clean cold run on another day, the first time you play it that day"
        case needed: "clean cold runs on \(days) different days, \(each)"
        default: "clean cold runs on \(days) more days, \(each)"
        }
    }
}
