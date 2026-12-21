import Coaching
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

    /// The tempo the rating suggests for next time
    /// (``TempoForNextTime``), from the song step's tempo, which the
    /// question names. Nil without a song tempo, and once a step on the
    /// song passed, as the coach said its next tempo.
    func nextTempo(after feeling: PracticeSession.Feeling) -> String? {
        guard !hasPassedASongStep, let bpm = record.songTempoBPM else { return nil }
        return TempoForNextTime(
            songTempoBPM: bpm, songRuns: songRuns, fullSpeedBPM: sessionSongFullSpeedBPM,
            stage: fullSpeedStage, coldRun: coldRunMilestone, rules: rules
        ).said(after: feeling)
    }

    /// Whether a step charting the song's runs passed this session.
    private var hasPassedASongStep: Bool {
        run.coaches.indices.contains { kinds[$0].chartsRuns && run.coaches[$0].hasPassed }
    }

    /// The runs of the session's song steps, in the order played.
    private var songRuns: [PracticeProgress.Rep] {
        record.orderedSteps.indices.filter { kinds[$0] == .song }
            .flatMap { record.orderedSteps[$0].orderedReps }
            .sorted { $0.playedAt < $1.playedAt }
            .map {
                PracticeProgress.Rep(
                    isClean: $0.isClean, isColdRun: $0.isColdRun, tempo: $0.tempo,
                    songTempo: $0.songTempo)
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
        guard run.step.kind.chartsRuns, let line = stepLine else { return }
        let person = record.person
        let calendar = Calendar.current
        // Try Again may come after the session has moved on: the ladder is
        // still the step's that passed, against its song's full speed.
        let (step, session, fullSpeed) = (run.index, record, songPlaying.fullSpeedBPM)
        problems.attempt(.notRead("the tempo for next time")) { [self] in
            let held = journal.heldTempoLines(
                of: [session], inARow: rules.cleanToPass, calendar: calendar)
            guard let pass = StepPass(ofStepOn: line, in: held) else { return }
            ladders[step] = PracticeProgress.TempoLadder(
                passedBPM: pass.bpm, earlierDays: try earlierBestDays(on: pass.line, for: person),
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
        guard let song = record.songID else { return nil }
        if case .part(_, let part) = stepSong {
            return TempoLine(song: song, sectionID: part.id)
        }
        return TempoLine(song: song, sectionID: nil)
    }
}
