/// What of its song a step's runs are over for it to pass on them.
enum OwnStretch: Equatable, Sendable {
    /// Any run: an item that isn't a song, or a song's cold run alone.
    case anything
    /// The whole song.
    case wholeSong
    /// The part, or the whole song.
    case part(SongFocus.Part)

    /// `step`'s own: its part, or its song, when it plays one.
    init(of step: PracticeStep) {
        guard step.kind.playsSong, let song = step.song else {
            self = .anything
            return
        }
        self = song.part.map(Self.part) ?? .wholeSong
    }

    /// Whether a run over `played` is over it.
    func includes(_ played: PlayedStretch) -> Bool {
        switch (self, played) {
        case (.anything, _), (.wholeSong, .wholeSong), (.part, .wholeSong): true
        case (.part(let part), .section(let id, _, _)): id == part.id
        case (.wholeSong, _), (.part, .loop): false
        }
    }

    /// What to play next, said in a sentence: "the whole song", "Chorus".
    var said: String? {
        switch self {
        case .anything: nil
        case .wholeSong: "the whole song"
        case .part(let part): part.name
        }
    }
}

extension RepCoach {
    /// What clean runs in a row over a passage that doesn't pass the item
    /// are worth, and what comes next, at `bpm`, the slowest of them:
    /// "5 clean in a row on the loop at 72 BPM. Widen it a bar each side,
    /// then play the whole song at 72." Nil unless the runs have reached
    /// the number to pass over one.
    public func heldPassageLine(atBPM bpm: Int?) -> String? {
        guard let passage = heldPassage, let next = own.said else { return nil }
        let held = "\(target) clean in a row"
        let tempo = bpm.map { " at \($0) BPM" } ?? ""
        let nextTempo = bpm.map { " at \($0)" } ?? ""
        return switch passage {
        case .loop:
            "\(held) on the loop\(tempo). Widen it a bar each side, then play \(next)\(nextTempo)."
        case .section(_, let name, _):
            "\(held) on \(name) alone\(tempo). Now play it with the bar before it, then \(next)\(nextTempo)."
        case .wholeSong: nil
        }
    }
}

extension RepCoach {
    /// What a whole-song step says when its minutes can't hold the clean
    /// runs that pass it, each `runSeconds` long at `bpm`: "5 whole runs
    /// at 72 BPM take about 22 minutes, more than this step's 4." with
    /// what to do with the time instead. Nil once passed, on a part's
    /// step, which passes on the part, when the runs fit, and in a step
    /// that isn't the song's own, as the eyes-closed step closing the
    /// session on a run or two of it.
    public func wholeRunsLine(runSeconds: Double, atBPM bpm: Int?, stepMinutes: Int) -> String? {
        let runsSeconds = runSeconds * Double(target)
        guard runs == .coldRunThenReps, own == .wholeSong, !hasPassed,
            runsSeconds > Double(stepMinutes * 60)
        else { return nil }
        let tempo = bpm.map { " at \($0) BPM" } ?? ""
        let minutes = Int((runsSeconds / 60).rounded())
        return "\(target) whole runs\(tempo) take about \(minutes) minutes, more than this step's"
            + " \(stepMinutes). Loop the hardest part to \(target) clean today, then play the"
            + " whole song once."
    }
}
