import Foundation
import Journal
import Practice
import SongTempo

/// How the first run went: the day's cold run, or a later sitting's, at
/// the tempo kept, and the song each step plays.
extension SessionModel {
    /// The step whose first run the session names: the one that played
    /// the day's cold run when it did, else the first that has a first run.
    /// By place, not by order of steps: a person can skip ahead to a later
    /// song step for the cold run and come back to an earlier one warm.
    private var namedFirstRunStep: Int? {
        run.coaches.firstIndex { $0.coldRun != nil }
            ?? run.coaches.firstIndex { $0.firstRun != nil }
    }

    /// The day's cold run, or, after it, this session's first run.
    var firstRun: Rep? { namedFirstRunStep.flatMap { run.coaches[$0].firstRun } }

    /// How `firstRun` went, as played: "clean at 72 of 92 BPM, with the
    /// guitar off"; nil before it is played.
    var firstRunSaid: String? {
        guard let step = namedFirstRunStep, let first = run.coaches[step].firstRun else {
            return nil
        }
        return (firstRuns[step] ?? HowPlayed()).said(first)
    }

    /// How the step's first run went, as played, once played: "Cold run:
    /// clean at 72 of 92 BPM", or a later sitting's "First run: …".
    var stepFirstRunLine: String? {
        guard let first = coach.firstRun else { return nil }
        let label = coach.coldRun == nil ? "First run" : "Cold run"
        return "\(label): \((firstRuns[run.index] ?? HowPlayed()).said(first))"
    }

    /// Moves the first runs of the steps that played the corrected song
    /// as the journal moved their reps, so the coach and Session Saved say
    /// the tempo that is kept: an undo puts back exactly those its change
    /// moved. A run played against another full speed (a correction saved
    /// on Try Again) was never at the old tempo, so it stays.
    func tempoCorrected(_ correction: TempoCorrector.Correction) {
        let path = correction.songPath
        if let undone = tempoCorrections.last(where: { $0.correction.id == correction.undoing }) {
            for (step, played) in undone.firstRunsBefore { firstRuns[step] = played }
        }
        if let finishing = correction.finishing {
            moveFirstRuns(ofSong: path, by: finishing.change)
        }
        let before = correction.move.map { moveFirstRuns(ofSong: path, by: $0.change) } ?? [:]
        tempoCorrections.append(
            TempoCorrectionMade(correction: correction, firstRunsBefore: before))
    }

    /// Moves the first runs played on the song at `path` against
    /// `change`'s old full speed to its new one, returning them as they
    /// were, by step.
    @discardableResult
    private func moveFirstRuns(ofSong path: String, by change: FullSpeedChange) -> [Int: HowPlayed]
    {
        var before: [Int: HowPlayed] = [:]
        for (step, played) in firstRuns
        where song(ofStep: step)?.path == path && played.fullSpeedBPM == change.old {
            before[step] = played
            firstRuns[step] = HowPlayed(
                tempoBPM: played.tempoBPM.map(change.moved), fullSpeedBPM: change.new,
                guitar: played.guitar)
        }
        return before
    }

    /// `bpm`, a rep's tempo on the song at `path` played at `date`, moved
    /// as the journal moved the reps saved by then: by each change since
    /// whose runs it would have been among, and back exactly by an undo of
    /// one that moved it.
    func tempo(_ bpm: Int?, ofSong path: String?, playedAt date: Date) -> Int? {
        var bpm = bpm
        var beforeChange: [UUID: Int?] = [:]
        for made in tempoCorrections where made.correction.songPath == path {
            let correction = made.correction
            if let undone = correction.undoing, let was = beforeChange[undone] {
                bpm = was
                continue
            }
            if let finishing = correction.finishing, date < finishing.playedBefore {
                bpm = bpm.map(finishing.change.moved)
            }
            if let move = correction.move, date < move.playedBefore {
                beforeChange[correction.id] = bpm
                bpm = bpm.map(move.change.moved)
            }
        }
        return bpm
    }

    /// The song step `index` plays: a song step's, or the song a review is
    /// of.
    func song(ofStep index: Int) -> SongFocus? {
        if case .review = steps[index], case .song(let path) = review { return .whole(path: path) }
        return steps[index].song
    }
}

/// What the coach makes of how the song plays: the dots' count, what the
/// heading says they count, whether a plain loop can be saved as a
/// section, and whether the cold run due would be over a loop.
extension SessionModel {
    /// Clean in a row now, for the coach's dots: none while the song plays
    /// over another stretch than the step's last run, as the next run
    /// starts the count again.
    var streak: Int {
        run.coach.streak(over: run.step.kind.playsSong ? songPlaying.covering : nil)
    }

    /// Whether the day's cold run, asked for next in a step on the whole
    /// song, would be played over a loop: not the whole song, so not its
    /// cold run, and no later run today can be.
    var coldRunIsOverALoop: Bool {
        guard run.coach.awaitsColdRun, case .whole = stepSong else { return false }
        return songPlaying.covering != .wholeSong
    }

    /// Whether a step whose runs are charted plays a loop that isn't one
    /// of the song's sections: its runs count here but aren't charted,
    /// until the loop is saved as a section.
    var playsAPlainLoop: Bool {
        guard run.step.kind.chartsRuns, case .loop = songPlaying.covering else { return false }
        return true
    }

    /// What the count of clean in a row is for, while a step on the song
    /// plays a stretch other than its own: "Chorus alone", "the whole
    /// song" in a step on one part, or a loop's, said to be uncharted only
    /// in a step whose runs are charted; nil for the step's own.
    var countsFor: String? {
        guard run.step.kind.playsSong else { return nil }
        switch songPlaying.covering {
        case .wholeSong:
            if case .part = stepSong { return "the whole song" }
            return nil
        case .section(let id, let name, _):
            if case .part(_, let part) = stepSong, part.id == id { return nil }
            return "\(name) alone"
        case .loop:
            return run.step.kind.chartsRuns ? "a loop, which isn't charted" : "a loop"
        }
    }
}

/// A change to a song's tempo saved during the session, and the first
/// runs it moved as they were, for an undo of it to put back.
struct TempoCorrectionMade {
    let correction: TempoCorrector.Correction
    let firstRunsBefore: [Int: HowPlayed]
}

/// How a run was played, or the session's song plays: its tempo at the
/// player's speed and the song's own (full speed), when known, whether the
/// song's guitar part was heard, and what of the song it covers.
struct HowPlayed: Equatable {
    var tempoBPM: Int?
    var fullSpeedBPM: Int?
    var guitar = GuitarPart.heard
    var covering = PlayedStretch.wholeSong

    /// "clean at 72 of 92 BPM", "not clean, at full speed (92 BPM), with
    /// the guitar off".
    func said(_ rep: Rep) -> String {
        rep.said(atBPM: tempoBPM, fullSpeedBPM: fullSpeedBPM)
            + (guitar == .silent ? ", with the guitar off" : "")
    }
}

extension PlayedStretch {
    /// What a run over it covered, as the journal keeps it.
    var coverage: RepCoverage {
        switch self {
        case .wholeSong: .wholeSong
        case .section(let id, let name, _): .section(id: id, name: name)
        case .loop: .loop
        }
    }
}
