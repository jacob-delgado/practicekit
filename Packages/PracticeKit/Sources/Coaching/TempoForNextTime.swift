import Journal
import Practice
import PracticeVocabulary

/// Where a step's pass held, as its own held lines show it: the line it
/// passed on, and the best tempo held there, which the ladder steps from
/// (``PracticeProgress/TempoLadder``).
public struct StepPass: Equatable, Sendable {
    /// The line it passed on.
    public let line: TempoLine
    /// The best tempo held there.
    public let bpm: Int

    /// A pass on `line`, held at `bpm`.
    public init(line: TempoLine, bpm: Int) {
        self.line = line
        self.bpm = bpm
    }

    /// The pass of a step on `song` whose run passed it over `passed`,
    /// from the step's own held lines `held`: on the line Progress charts
    /// those runs on, the section's or the whole song's. Nil for a pass
    /// on a plain loop, which no line charts, and when nothing held there.
    public init?(passedOver passed: PlayedStretch, of song: SongID, in held: HeldTempoLines) {
        let line: TempoLine
        switch passed {
        case .wholeSong: line = TempoLine(song: song, sectionID: nil)
        case .section(let id, _, _): line = TempoLine(song: song, sectionID: id)
        case .loop: return nil
        }
        guard let best = held.days(of: line).map(\.bpm).max() else { return nil }
        self.init(line: line, bpm: best)
    }
}

/// The tempo a session's rating suggests for the song next time, from the
/// tempo of its song step, which the question names (docs/design.md,
/// *The method*): a step down when it felt too hard, as the method takes
/// off when it falls apart; the same otherwise, as the method moves it up
/// for passes on separate days, not for how it felt; at full speed,
/// what's left.
public struct TempoForNextTime: Sendable {
    private let songTempoBPM: Int
    private let songRuns: [PracticeProgress.Rep]
    private let fullSpeedBPM: Int?
    private let stage: FullSpeedStage?
    private let rules: PracticeRules

    /// For a session whose song step played at `songTempoBPM`, its runs
    /// of the song `songRuns`, in the order played, of a song at
    /// `fullSpeedBPM` and, as the session started, `stage`, its cold run
    /// making `coldRun`, under `rules`.
    public init(
        songTempoBPM: Int, songRuns: [PracticeProgress.Rep], fullSpeedBPM: Int?,
        stage: FullSpeedStage?, coldRun: ColdRunMilestone?, rules: PracticeRules
    ) {
        self.songTempoBPM = songTempoBPM
        self.songRuns = songRuns
        self.fullSpeedBPM = fullSpeedBPM
        // Today's last cold run needed leaves nothing but keeping it, as
        // the summary says above.
        self.stage = if case .songLearned = coldRun { .ready } else { stage }
        self.rules = rules
    }

    /// What to play next time, after the session felt `feeling`.
    public func said(after feeling: PracticeSession.Feeling) -> String {
        if feeling == .tooHard { return "Next time, start at \(tooHardStart) BPM." }
        if let atFullSpeed { return atFullSpeed }
        return
            "Next time, stay at \(songTempoBPM) BPM: \(PracticeMethod.cleanInARow) clean in a row "
            + "there on \(rules.daysToTempoUp) different days moves it up."
    }

    /// Where too hard starts next time: a tenth of full speed under the
    /// song step's tempo; but where the session already came down to a
    /// clean run under its fastest, and no faster than that tempo, the
    /// clean run's, not a second step down.
    private var tooHardStart: Int {
        let warm = songRuns.filter { !$0.isColdRun }
        if let clean = warm.last(where: \.isClean)?.tempoBPM,
            let fastest = warm.compactMap(\.tempoBPM).max(), clean < fastest,
            clean <= songTempoBPM
        {
            return clean
        }
        return max(songTempoBPM - rules.tempoDown(forFullSpeed: fullSpeedBPM), 1)
    }

    /// At full speed or past it, what's left: holding it, then the cold
    /// runs with the song's guitar off; nil under full speed.
    private var atFullSpeed: String? {
        guard let stage, let fullSpeedBPM, songTempoBPM >= fullSpeedBPM else { return nil }
        switch stage {
        case .belowFullSpeed:
            return
                "Next time, stay at full speed: \(PracticeMethod.cleanInARow) clean in a row there, "
                + "then a clean cold run with the song's guitar off on "
                + "\(rules.coldRunDaysToPass) different days."
        case .atFullSpeed:
            return "Next time, stay at full speed: what's left is the cold run "
                + "with the song's guitar off."
        case .ready:
            return "Next time, play it at full speed every so often so it stays."
        }
    }
}
