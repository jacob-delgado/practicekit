import AudioEngine
import Journal
import Library

/// What Song Tempo says, worked out from what the sheet holds: each tempo
/// listed, what the tempo found may be off by, how the tapping goes, and
/// what a choice does to the runs (docs/design.md, *Songs*).
struct TempoWords {
    /// The song's tempo and the one found, which corrections are of.
    let tempo: CorrectableTempo
    /// Whether the tempo is as found, not yet confirmed.
    let isEstimated: Bool
    /// Whether the song's beats were found, so the click plays the tempo
    /// chosen when it can.
    let hasBeats: Bool
    /// The tempo of the beats found, which the click plays, or a share of
    /// (``ClickGrid``); nil until they are found.
    var foundBeatsBPM: Double?
    /// Whether the journal is open, so a tempo can be chosen.
    let canCorrect: Bool
    /// The correction chosen; nil keeps the tempo there is.
    let choice: TempoCorrection?
    /// The person's own tempo, tapped or typed; nil before there is one.
    let own: TempoCorrection?
    /// The song's speed, 1 at full speed.
    let speed: Double

    private var hasTempo: Bool { tempo.fullSpeed != nil }

    /// "46 BPM, half: if your foot lands on every other beat at 92", "92
    /// BPM, estimated": the tempo first, then when it's the one.
    func label(_ listed: TempoCorrection?) -> String {
        guard let listed else {
            return "\(tempo.fullSpeed.map(Self.shown) ?? "No tempo"), "
                + (isEstimated ? "estimated" : "as it is")
        }
        let name = shortLabel(listed)
        guard let found = tempo.found else { return name }
        return switch listed {
        case .halve: "\(name): if your foot lands on every other beat at \(found)"
        case .double: "\(name): if your foot lands twice each beat at \(found), a half-time feel"
        case .third: "\(name): if your foot lands every third beat at \(found), as in a slow blues"
        case .triple: "\(name): a waltz found once a bar, or 6/8 counted in eighths"
        case .asFound, .tapped, .typed: name
        }
    }

    /// "46 BPM, half", for the hint that taps match it.
    func shortLabel(_ correction: TempoCorrection) -> String {
        let bpm = tempo.tempo(of: correction).map(Self.shown) ?? ""
        return switch correction {
        case .asFound: "\(bpm), as estimated"
        case .halve: "\(bpm), half"
        case .double: "\(bpm), double"
        case .third: "\(bpm), a third"
        case .triple: "\(bpm), three times"
        case .tapped, .typed: "\(bpm), your own"
        }
    }

    /// The person's own tempo, or how to have one.
    var ownLabel: String {
        own.flatMap(tempo.tempo(of:)).map { "\(Self.shown($0)), your own" }
            ?? "Your own: tap along, or type it below"
    }

    /// Under the tempos: how sure the tempo is, and how to tell.
    var explanation: String {
        guard hasTempo else {
            return "No tempo was found in this song. Tap along below, or type the tempo a tab "
                + "prints."
        }
        let listen =
            hasBeats
            ? " Play the song with the click: choose the tempo whose click lands with your "
                + "foot. Counting 1 2 3 4, the snare usually hits on 2 and 4."
            : " Not sure? Tap along below."
        guard isEstimated else {
            return "The beat you'd tap your foot to. If it isn't, choose another." + listen
        }
        return "Estimated by listening, so it may be \(offBy) the beat you'd tap your foot to."
            + listen
    }

    /// "twice or half": what the tempo found may be of the felt beat, by
    /// the corrections offered.
    private var offBy: String {
        tempo.offered.compactMap { correction -> String? in
            switch correction {
            case .halve: "twice"
            case .double: "half"
            case .third: "three times"
            case .triple: "a third"
            case .asFound, .tapped, .typed: nil
            }
        }
        .formatted(.list(type: .or))
    }

    /// What the speed does to a tempo tapped, when the song isn't playing
    /// at full speed.
    var speedNote: String? {
        guard speed != 1 else { return nil }
        return "Tap what you hear at \(Int((speed * 100).rounded()))%: it's worked out for full "
            + "speed."
    }

    /// How the tapping is going: `taps` so far, which came to `heard`.
    func tapHint(taps: Int, heard: TapReading?) -> String {
        switch heard {
        case nil:
            guard taps > 0 else { return "Press T each time your foot lands." }
            let left = TempoSheet.tapsNeeded - taps
            // Taps that don't agree yet give no tempo, however many.
            guard left > 0 else { return "Tap steadily, each time your foot lands." }
            return left == 1 ? "1 more tap" : "\(left) more taps"
        case .tooFast:
            return "Too fast for a song's beat: tap once a beat, as your foot would."
        case .tooSlow:
            return "Too slow for a song's beat: tap once a beat, as your foot would."
        case .matchesTempo:
            return "Your taps match \(label(nil))."
        case .matches(let correction):
            let faster = [.double, .triple].contains(correction)
            return "Your taps match \(shortLabel(correction))."
                + (faster ? " Sure that's your foot, not the strums?" : "")
        case .near(let listed, let bpm):
            return nearHint(tapped: bpm, near: listed.flatMap(tempo.tempo(of:)) ?? tempo.fullSpeed)
        case .differs(let bpm):
            guard taps >= TempoSheet.tapsSteady else {
                return "\(Self.shown(bpm)) so far: keep tapping to steady it."
            }
            let steady = "\(Self.shown(bpm)) from \(taps) taps: steady, you can stop."
            let toChoose = hasTempo && canCorrect && choice != own
            return toChoose ? steady + " Choose it above to use it." : steady
        }
    }

    /// "104 BPM is close to 92: taps often rush."
    private func nearHint(tapped bpm: Int, near listed: Int?) -> String {
        guard let listed else { return "\(Self.shown(bpm)) so far: keep tapping to steady it." }
        let drift = bpm > listed ? "rush" : "drag"
        let check =
            hasBeats
            ? "choose \(listed) and listen to its click"
            : "choose \(listed) if it's your foot's beat"
        return "\(Self.shown(bpm)) is close to \(listed): taps often \(drift). Keep tapping, or "
            + "\(check)."
    }

    /// What's said under the form: why a tempo typed was refused (`refused`
    /// is the number, nil when it was none), or what the choice does to
    /// the runs `moves` counts.
    func note(refused: Double??, moves: TempoCorrector.Moves?) -> String? {
        if let refused { return refusedNote(refused) }
        let notes = [clickNote, roundingNote, moveNote(moves)].compactMap(\.self)
        return notes.isEmpty ? nil : notes.joined(separator: " ")
    }

    /// "Over 240 BPM: the tab likely counts eighth notes. Type half: 150."
    private func refusedNote(_ refused: Double?) -> String {
        let songTempos = TempoCorrection.songTempos
        let (slowest, fastest) = (Int(songTempos.lowerBound), Int(songTempos.upperBound))
        let range = "A song's beat runs from \(slowest) to \(fastest) BPM."
        guard let bpm = refused?.rounded() else { return "Type the tempo as a number. " + range }
        if bpm > songTempos.upperBound {
            let half = (bpm / 2).rounded()
            guard songTempos.contains(half) else { return range }
            return "Over \(fastest) BPM: the tab likely counts eighth notes. Type half: "
                + "\(Int(half))."
        }
        let double = bpm * 2
        guard songTempos.contains(double) else { return range }
        return "Under \(slowest) BPM: the tab likely counts half notes. Type double: "
            + "\(Int(double))."
    }

    /// For a tempo the click can't play: it keeps to the beats found, so
    /// listening to it says nothing of the tempo chosen.
    private var clickNote: String? {
        guard let foundBeatsBPM, let chosen = choice.flatMap(tempo.tempo(of:)) ?? tempo.fullSpeed,
            !ClickGrid.canPlay(chosen, onBeatsAt: foundBeatsBPM)
        else { return nil }
        return "The click can't play \(chosen) BPM: it plays the beats found, "
            + "\(Int(foundBeatsBPM.rounded())) BPM."
    }

    /// For a tempo typed near the one estimated: tabs round, so the
    /// recording may be the better measure. The click plays the same beats
    /// for both, so it can't tell them apart.
    private var roundingNote: String? {
        guard isEstimated, case .typed(let typed) = choice, let estimated = tempo.fullSpeed,
            abs(Double(typed) / Double(estimated) - 1) <= Self.roundingLeeway
        else { return nil }
        let sameClick = foundBeatsBPM.map {
            ClickGrid(fullSpeedBPM: typed, foundBPM: $0)
                == ClickGrid(fullSpeedBPM: estimated, foundBPM: $0)
        }
        let same = sameClick == true ? ", and the click plays the same beats for both" : ""
        return "The recording measures \(estimated) BPM\(same). Tabs often round: keep "
            + "\(estimated) unless you're sure of \(typed)."
    }

    /// How far a tab's tempo can be from the one estimated and still be
    /// the same beat, rounded.
    private static let roundingLeeway = 0.08

    /// What the correction chosen does to the runs: the best clean run's
    /// tempo before and after, in the slider's terms, once `moves` is
    /// read; with nothing chosen, what choosing would move.
    private func moveNote(_ moves: TempoCorrector.Moves?) -> String? {
        let everything = "runs and tempo goals on this song"
        guard let choice else {
            guard let moves, moves.moved > 0 else { return nil }
            return "Choosing another tempo moves all \(moves.moved) \(everything) to match."
        }
        guard let moves else {
            return "All \(everything) change to match: a run at 75% of full speed stays at 75%."
        }
        guard moves.moved > 0 else { return nil }
        let all = "All \(moves.moved) \(everything) change to match."
        guard let best = moves.bestClean, let old = tempo.fullSpeed,
            let new = tempo.tempo(of: choice), let change = FullSpeedChange(from: old, to: new)
        else { return all }
        let moved = change.moved(best)
        let (before, after) = (Self.percent(best, of: old), Self.percent(moved, of: new))
        let share = before == after ? "still \(after)%" : "\(after)%"
        return "Nothing is lost: your best clean run, \(best) BPM, becomes \(moved) BPM, "
            + "\(share) of full speed. " + all
    }

    private static func percent(_ bpm: Int, of fullSpeed: Int) -> Int {
        Int((Double(bpm) / Double(fullSpeed) * 100).rounded())
    }

    /// "92 BPM".
    static func shown(_ bpm: Int) -> String { "\(bpm) BPM" }
}
