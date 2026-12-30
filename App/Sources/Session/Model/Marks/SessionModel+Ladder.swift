import Coaching
import Foundation
import Journal
import Library
import Practice
import PracticeVocabulary

/// Where a pass leaves the tempo (docs/design.md, *The method*).
extension SessionModel {
    /// Where the step's pass leaves its tempo, and the tempo to play next
    /// time; nil before it passes at a known tempo over its own stretch, a
    /// section holding its part or the whole song, after a pass on a loop,
    /// whose runs Progress doesn't chart, and in a step whose runs aren't
    /// charted.
    var ladder: PracticeProgress.TempoLadder? { ladders[run.index] }

    /// What the clean runs in a row over a loop or another section are
    /// worth, which don't pass the step, and what comes next, at the
    /// slowest of them: "5 clean in a row on the loop at 72 BPM. Widen it
    /// a bar each side, then play the whole song at 72." A part marked in
    /// others of the song's steps back out through them: "…then all of
    /// Chorus 2, then the whole song".
    var heldPassageLine: String? {
        let reps = record.orderedSteps[run.index].orderedReps.filter { !$0.isColdRun }
        let slowest = reps.suffix(coach.target).compactMap(\.tempoBPM).min()
        return coach.heldPassageLine(
            atBPM: slowest, among: stepPlayer?.songSections ?? SongSections())
    }

    /// What to do with the rest of the step once it has passed
    /// (``PracticeProgress/TempoLadder/restOfStep(steppingOut:)``): for a
    /// part marked in others of the song, ending with a run back out
    /// through them ("…, then play all of Chorus once at 80"); nil before
    /// the step passes.
    var restOfStep: String? {
        guard let ladder else { return nil }
        let wayOut = run.step.step.song?.part.flatMap {
            stepPlayer?.songSections.wayOut(from: $0.id)
        }
        return ladder.restOfStep(steppingOut: wayOut)
    }

    /// The first stretch of the way out the rest of the step ends with
    /// (``SongSections/firstWayOut(from:)``), to loop beside it: "Loop All
    /// of Chorus". Nil where it names none, and before the step passes.
    var wayOutLoop: SongSections.WayOutLoop? {
        guard ladder != nil, let part = run.step.step.song?.part else { return nil }
        return stepPlayer?.songSections.firstWayOut(from: part.id)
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
    /// session has held over the step's own stretch, a section holding its
    /// part or the whole song, the first held of those, against the best
    /// held there on each day before the session's.
    func noteLadder() {
        guard run.step.kind.chartsRuns, let line = stepLine else { return }
        let around = linesAroundStepPart
        let calendar = Calendar.current
        // Try Again may come after the session has moved on: the ladder is
        // still the step's that passed, against its song's full speed.
        let (step, session, fullSpeed) = (run.index, record, songPlaying.fullSpeedBPM)
        problems.attempt(.notRead("the tempo for next time")) { [self] in
            let held = journal.heldTempoLines(
                of: [session], inARow: rules.cleanToPass, calendar: calendar)
            guard let pass = StepPass(ofStepOn: line, around: around, in: held) else { return }
            ladders[step] = PracticeProgress.TempoLadder(
                passedBPM: pass.bpm,
                earlierDays: try earlierBestDays(on: pass.line, passedAt: pass.bpm),
                fullSpeedBPM: fullSpeed, today: session.day.start(in: calendar),
                calendar: calendar, rules: rules)
        }
    }

    /// `line`'s best tempo held on the days before the session's that a
    /// pass at `passedBPM` steps from, read from its day summaries as the
    /// step passes, at the song's tempo now: a correction of it moves
    /// them with the pass.
    private func earlierBestDays(
        on line: TempoLine, passedAt passedBPM: Int
    ) throws -> [PracticeProgress.TempoLadder.Day] {
        try journal.earlierDays(
            of: line, for: record.person, before: record.day, passedAtBPM: passedBPM,
            passesCounted: rules.daysToTempoUp - 1
        ).map { PracticeProgress.TempoLadder.Day(day: $0.day, bpm: $0.bpm) }
    }

    /// The tempo lines of the sections holding the step's part, the
    /// innermost first: runs over each pass it, and chart on its line.
    /// None in a step on the whole song.
    private var linesAroundStepPart: [TempoLine] {
        guard let song = record.songID, case .part(_, let part) = stepSong,
            let sections = stepPlayer?.songSections
        else { return [] }
        return sections.holding(all: part.seconds).filter { $0.id != part.id }
            .map { TempoLine(song: song, sectionID: $0.id) }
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
