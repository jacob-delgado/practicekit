import Foundation
import Journal
import Library
import Practice

/// Where a pass leaves the tempo (docs/design.md, *The method*).
extension SessionModel {
    /// Where the step's pass leaves its tempo, and the tempo to play next
    /// time; nil before it passes over its own stretch at a known tempo,
    /// and in a step whose runs aren't charted.
    var ladder: PracticeProgress.TempoLadder? { ladders[run.index] }

    /// What the clean runs in a row over a loop or another section are
    /// worth, which don't pass the step, and what comes next, at the
    /// slowest of them: "5 clean in a row on the loop at 72 BPM. Widen it
    /// a bar each side, then play the whole song at 72."
    var heldPassageLine: String? {
        let reps = record.orderedSteps[run.index].orderedReps.filter { !$0.isColdRun }
        let slowest = reps.suffix(coach.target).compactMap(\.tempoBPM).min()
        return coach.heldPassageLine(atBPM: slowest)
    }

    /// The tempo the rating suggests for next time, from the song step's
    /// tempo, which the question names: a step down when it felt too
    /// hard, as the method takes off when it falls apart; the same
    /// otherwise, as the method moves it up for passes on separate days,
    /// not for how it felt; at full speed, what's left. Nil without a
    /// song tempo, and once a step on the song passed, as the coach said
    /// its next tempo.
    func nextTempo(after feeling: PracticeSession.Feeling) -> String? {
        guard !hasPassedASongStep, let bpm = record.songTempoBPM else { return nil }
        let (inARow, days) = (rules.cleanToPass, rules.daysToTempoUp)
        if feeling == .tooHard { return "Next time, start at \(tooHardStart(from: bpm)) BPM." }
        if let atFullSpeed = stayAtFullSpeed(bpm) { return atFullSpeed }
        return "Next time, stay at \(bpm) BPM: \(inARow) clean in a row there "
            + "on \(days) different days moves it up."
    }

    /// Whether a step charting the song's runs passed this session.
    private var hasPassedASongStep: Bool {
        run.coaches.indices.contains { kinds[$0].chartsRuns && run.coaches[$0].hasPassed }
    }

    /// Where too hard starts next time: a tenth of full speed under
    /// `bpm`; but where the session already came down to a clean run
    /// under its fastest, and no faster than `bpm`, the tempo that felt
    /// too hard, that clean tempo, not a second step down.
    private func tooHardStart(from bpm: Int) -> Int {
        let reps = record.orderedSteps.indices.filter { kinds[$0] == .song }
            .flatMap { record.orderedSteps[$0].orderedReps }.filter { !$0.isColdRun }
            .sorted { $0.playedAt < $1.playedAt }
        if let clean = reps.last(where: \.isClean)?.tempoBPM,
            let fastest = reps.compactMap(\.tempoBPM).max(), clean < fastest, clean <= bpm
        {
            return clean
        }
        return max(bpm - rules.tempoDown(forFullSpeed: sessionSongFullSpeedBPM), 1)
    }

    /// At full speed or past it, what's left: holding it, then the cold
    /// runs with the song's guitar off; nil under full speed. Today's
    /// last cold run needed leaves nothing but keeping it, as the sheet
    /// above says.
    private func stayAtFullSpeed(_ bpm: Int) -> String? {
        guard let before = fullSpeedStage, let fullSpeed = sessionSongFullSpeedBPM, bpm >= fullSpeed
        else { return nil }
        let stage = coldRunMilestone == .songLearned ? .ready : before
        switch stage {
        case .belowFullSpeed:
            return "Next time, stay at full speed: \(rules.cleanToPass) clean in a row there, "
                + "then a clean cold run with the song's guitar off on "
                + "\(rules.coldRunDaysToPass) different days."
        case .atFullSpeed:
            return "Next time, stay at full speed: what's left is the cold run "
                + "with the song's guitar off."
        case .ready:
            return "Next time, play it at full speed now and then so it stays."
        }
    }

    /// "5 whole runs at 72 BPM take about 22 minutes, more than this
    /// step's 4.", and what to do instead, while the song plays too long
    /// at its speed for the runs that pass the step to fit its minutes.
    var wholeRunsLine: String? {
        guard run.step.kind.playsSong, let seconds = songPlaying.wholeRunSeconds else { return nil }
        return coach.wholeRunsLine(
            runSeconds: seconds, atBPM: songPlaying.tempoBPM, stepMinutes: run.step.minutes)
    }

    /// Works the ladders out again from the tempos as they now stand, once
    /// a correction of the song's tempo has moved them: the step's pass,
    /// earlier days and full speed alike. Another passed step's is worked
    /// out again on going back to it.
    func tempoMoved() {
        readSongBefore()
        earlierBestDays = [:]
        ladders = [:]
        if run.coach.hasPassed { noteLadder() }
    }

    /// Works the step's ladder out again against the full speed of the
    /// song now showing; the days' tempos it steps from haven't moved.
    func fullSpeedShowingChanged() {
        ladders[run.index] = nil
        if run.coach.hasPassed { noteLadder() }
    }

    /// Works out where the step's pass leaves its tempo: the best this
    /// session has held over the step's own stretch, against the best held
    /// on each earlier day.
    func noteLadder() {
        guard run.step.kind.chartsRuns, let line = stepLine, let person = record.person else {
            return
        }
        let calendar = Calendar.current
        // Try Again may come after the session has moved on: the ladder is
        // still the step's that passed, against its song's full speed.
        let (step, session, fullSpeed) = (run.index, record, songPlaying.fullSpeedBPM)
        problems.attempt(.notRead("the tempo for next time")) { [self] in
            let held = try journal.heldTempoLines(
                of: [session], inARow: rules.cleanToPass, calendar: calendar)
            // A part's step passes on runs of the whole song too: then
            // the tempo steps from the whole song's line.
            let whole = TempoLine(songPath: line.songPath, sectionID: nil)
            guard let passedOn = [line, whole].first(where: { !held.days(of: $0).isEmpty }),
                let passed = held.days(of: passedOn).map(\.bpm).max()
            else { return }
            ladders[step] = PracticeProgress.TempoLadder(
                passedBPM: passed, earlierDays: try earlierBestDays(on: passedOn, for: person),
                fullSpeedBPM: fullSpeed, today: session.startedAt, calendar: calendar,
                rules: rules)
        }
    }

    /// `line`'s best tempo held on each day before the session's.
    private func earlierBestDays(
        on line: TempoLine, for person: Person
    ) throws -> [PracticeProgress.TempoLadder.Day] {
        if let days = earlierBestDays[line] { return days }
        let calendar = Calendar.current
        let before = DateInterval(
            start: .distantPast, end: calendar.startOfDay(for: record.startedAt))
        let days = try journal.heldTempoLines(
            for: person, in: before, inARow: rules.cleanToPass, calendar: calendar
        ).days(of: line).map { PracticeProgress.TempoLadder.Day(day: $0.day, bpm: $0.bpm) }
        earlierBestDays[line] = days
        return days
    }

    /// The tempo line the step's runs chart on: its part's, or the whole
    /// song's.
    private var stepLine: TempoLine? {
        guard let path = record.songPath else { return nil }
        if case .part(_, let part) = stepSong {
            return TempoLine(songPath: path, sectionID: part.id)
        }
        return TempoLine(songPath: path, sectionID: nil)
    }
}
