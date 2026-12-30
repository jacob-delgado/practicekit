import PracticeVocabulary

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

    /// Whether a run over `played` is over it: for a part, over the part,
    /// or over a stretch playing all of it, as a run over a chorus plays a
    /// hard bar inside it.
    func includes(_ played: PlayedStretch) -> Bool {
        switch (self, played) {
        case (.anything, _), (.wholeSong, .wholeSong), (.part, .wholeSong): true
        case (.part(let part), .section(let id, _, let loop)):
            id == part.id || part.isPlayedWhole(by: loop)
        case (.part(let part), .loop(let passage)): part.isPlayedWhole(by: passage.seconds)
        case (.wholeSong, _): false
        }
    }

    /// The part's identity, for a part.
    var partID: SectionID? {
        if case .part(let part) = self { part.id } else { nil }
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

extension SongFocus.Part {
    /// Whether a run over `stretch` plays all of it
    /// (``SongSection/isPlayedWhole(by:)``).
    fileprivate func isPlayedWhole(by stretch: ClosedRange<Double>) -> Bool {
        SongSection(id: id, name: name, start: seconds.lowerBound, end: seconds.upperBound)
            .isPlayedWhole(by: stretch)
    }
}

extension SongSections {
    /// The sections, the person's that share a name numbered in song
    /// order ("Chorus 1", "Chorus 2") as a session's steps name them
    /// (``SongFocus/Part/numbered(_:)``), so a part is named alike
    /// wherever it is said; a suggestion keeps its name.
    public func numberedAsParts() -> SongSections {
        let parts = SongFocus.Part.numbered(
            all.filter(\.isConfirmed).map {
                SongFocus.Part(id: $0.id, name: $0.name, seconds: $0.range)
            })
        let names = Dictionary(
            parts.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        return SongSections(
            all.map { section in
                var named = section
                named.name = names[section.id] ?? section.name
                return named
            })
    }

    /// The way back out from the section `id` to the whole song, said:
    /// through each section it lies inside, the innermost first ("all of
    /// Solo end, then all of Solo"), or from one it lies across into the
    /// next ("from Verse into Chorus"), as a teacher steps a student back
    /// out of a spot (``setting(of:)``), never through a span saved over
    /// several (``isSpan(_:)``), as the whole song comes next anyway. It
    /// stops before `next`, the part played after, which the sentence
    /// names. Nil for a section of the form, and for one not among them.
    public func wayOut(from id: SectionID, before next: SectionID? = nil) -> String? {
        let form = SongSections(all.filter { $0.id == id || !isSpan($0) })
        guard let section = form.all.first(where: { $0.id == id }) else { return nil }
        let ways: [String]
        switch form.setting(of: section) {
        case nil:
            return nil
        case .inside(let around):
            ways = around.prefix { $0.id != next }.map { "all of \($0.name)" }
        case .across(let across):
            guard !across.contains(where: { $0.id == next }), let first = across.first,
                let last = across.last
            else { return nil }
            ways = [
                first.id == last.id
                    ? "all of \(first.name)" : "from \(first.name) into \(last.name)"
            ]
        }
        return ways.isEmpty ? nil : ways.joined(separator: ", then ")
    }
}

extension RepCoach {
    /// What clean runs in a row over a passage that doesn't pass the item
    /// are worth, and what comes next, at `bpm`, the slowest of them:
    /// "5 clean in a row on the loop at 72 BPM. Widen it a bar each side,
    /// then play the whole song at 72." A section marked in others of
    /// `sections` steps back out through them, as a teacher steps a
    /// student back out: "…from the bar before it into the bar after,
    /// then all of Chorus, then the whole song"
    /// (``SongSections/wayOut(from:before:)``). Nil unless the runs have
    /// reached the number to pass over one.
    public func heldPassageLine(
        atBPM bpm: Int?, among sections: SongSections
    )
        -> String?
    {
        guard let passage = heldPassage, let next = own.said else { return nil }
        let held = "\(target) clean in a row"
        let tempo = bpm.map { " at \($0) BPM" } ?? ""
        let nextTempo = bpm.map { " at \($0)" } ?? ""
        return switch passage {
        case .loop:
            "\(held) on the loop\(tempo). Widen it a bar each side, then play \(next)\(nextTempo)."
        case .section(let id, let name, _):
            "\(held) on \(name) alone\(tempo). Now play it from the bar before it into the bar after, then "
                + (sections.wayOut(from: id, before: own.partID).map { "\($0), then " } ?? "")
                + "\(next)\(nextTempo)."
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

extension PlayedStretch {
    /// What clean runs in a row over it count for, in a step of `kind`
    /// on `song`, while it isn't the step's own stretch, nor a section or
    /// a loop playing all of the step's part: "Chorus alone",
    /// "the whole song" in a step on one part, or a loop's, said to be
    /// left off Progress only in a step whose runs it charts. Nil for the
    /// step's own, and in a step that plays no song.
    public func countsFor(inStepOf kind: StepKind, on song: SongFocus?) -> String? {
        guard kind.playsSong else { return nil }
        switch self {
        case .wholeSong:
            if case .part = song { return "the whole song" }
            return nil
        case .section(let id, let name, let loop):
            if case .part(_, let part) = song, part.id == id || part.isPlayedWhole(by: loop) {
                return nil
            }
            return "\(name) alone"
        case .loop(let passage):
            if case .part(_, let part) = song, part.isPlayedWhole(by: passage.seconds) {
                return nil
            }
            return kind.chartsRuns ? "a loop, which Progress doesn't show" : "a loop"
        }
    }

    /// Whether it is a loop that isn't one of the song's sections, in a
    /// step of `kind` whose runs are charted: its runs count there, but
    /// aren't charted until it is saved as a section.
    public func isUnchartedLoop(inStepOf kind: StepKind) -> Bool {
        guard kind.chartsRuns, case .loop = self else { return false }
        return true
    }
}

extension RepCoach {
    /// What its dots count: "Clean in a row", with what for while that
    /// isn't the step's own stretch, `countsFor` ("Clean in a row: Chorus
    /// alone"), and that the count comes next right after the cold run
    /// ("Next: 5 clean in a row"), as empty dots under a clean cold run
    /// read as if it didn't count. Once passed, nil, as the line saying
    /// so is the heading.
    public func countHeading(countsFor: String?) -> String? {
        if let countsFor { return "Clean in a row: \(countsFor)" }
        if hasPassed { return nil }
        let countStarts = coldRun != nil && reps.isEmpty
        return countStarts ? "Next: \(target) clean in a row" : "Clean in a row"
    }
}
