import AudioEngine
import Foundation
import Journal
import Library
import SongTempo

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
                + (isEstimated ? "estimated" : "confirmed")
        }
        let name = shortLabel(listed)
        guard let found = tempo.found else { return name }
        return switch listed {
        case .halve:
            "\(name): if your foot lands on every other beat at \(found), as in a ballad with "
                + "busy hi-hats"
        case .double: "\(name): if your foot lands twice each beat at \(found), as in fast punk"
        case .third:
            "\(name): if your foot lands on every third beat at \(found), as in a slow blues"
        case .triple:
            "\(name): if your foot lands three times each beat at \(found), as in a waltz "
                + "where only the 1 was heard"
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
            ?? "Your own: tap along, or type a tab's tempo below"
    }

    /// Under the tempos: what to keep in mind about a tab's tempo typed
    /// near the one estimated, or else how sure the tempo is, and how to
    /// tell.
    var footer: String { roundingNote ?? explanation }

    /// How sure the tempo is, and how to tell.
    private var explanation: String {
        guard hasTempo else {
            return "No tempo was found in this song. Press Space, count \(Self.counting(4)) with "
                + "it (the snare usually hits on 2 and 4) and tap along below, or type the tempo "
                + "a tab prints (in 6/8 or 12/8, often two thirds of it)."
        }
        let sure =
            isEstimated
            ? "Estimated by listening, so it may be \(offBy) the beat you'd tap your foot to."
            : "You confirmed this as the beat you'd tap your foot to. If it isn't, choose "
                + "another."
        return sure + " " + howToTell
    }

    /// How to find the beat: by the click on the beats found, or else by
    /// counting along and tapping.
    private var howToTell: String {
        let waltz = offersThirds ? " In a waltz, count \(Self.counting(3))." : ""
        guard hasBeats else {
            return "Press Space, count \(Self.counting(4)) with the song (the snare usually hits "
                + "on 2 and 4) and tap along below." + waltz
        }
        return
            "Press Space, tap your foot to the song, and choose the tempo that \(Self.onceAFoot), "
            + "not twice or every other time. Counting \(Self.counting(4)), the snare usually "
            + "hits on 2 and 4." + waltz
    }

    /// What the click does at the foot's beat: once each footfall, which
    /// twice or half as fast doesn't.
    private static let onceAFoot = "clicks once each time your foot lands"

    /// "1 2 3 4", counting to `beats`, kept on one line.
    private static func counting(_ beats: Int) -> String {
        (1...beats).map(String.init).joined(separator: "\u{A0}")
    }

    /// Whether a third or three times the tempo is offered: a waltz's
    /// beat may have been found once a bar, or three times in one.
    private var offersThirds: Bool {
        tempo.offered.contains { $0 == .third || $0 == .triple }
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
            return "Your taps match \(shortLabel(correction))." + Self.check(correction)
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

    /// The question a match of another beat asks: tapping strums gives
    /// twice or three times the foot's beat; only the snare, half of it;
    /// only each bar's first beat in a waltz, a third.
    private static func check(_ correction: TempoCorrection) -> String {
        switch correction {
        case .double, .triple: " Sure that's your foot, not the strums?"
        case .halve: " Sure that's every beat, not just the snare?"
        case .third: " Sure that's every beat, not just the first of each bar?"
        case .asFound, .tapped, .typed: ""
        }
    }

    /// "104 BPM is close to 92: early taps often rush.", with what to do:
    /// with the click, keep 92 if it's chosen, else choose it and listen;
    /// without, keep tapping to check, as 92 is likely the beat.
    private func nearHint(tapped bpm: Int, near listed: Int?) -> String {
        guard let listed else { return "\(Self.shown(bpm)) so far: keep tapping to steady it." }
        let close =
            "\(Self.shown(bpm)) is close to \(listed): early taps often "
            + (bpm > listed ? "rush" : "drag")
        guard hasBeats else {
            return close + ", so \(listed) is likely the beat. Keep tapping, slow and even, to "
                + "check."
        }
        let check =
            listed == chosenTempo
            ? "keep \(listed) if it \(Self.onceAFoot)"
            : "choose \(listed) and listen to the click"
        return close + ". Keep tapping, or \(check)."
    }

    /// The tempo chosen, in whole BPM; nil with none.
    private var chosenTempo: Int? { choice.flatMap(tempo.tempo(of:)) ?? tempo.fullSpeed }

    /// What's said under the form: why a tempo typed was refused (`refused`
    /// is the number, nil when it was none), or what the choice does to
    /// the runs `moves` counts.
    func note(refused: Double??, moves: TempoCorrector.Moves?) -> String? {
        if let refused { return refusedNote(refused) }
        return moveNote(moves)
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

    /// What the click plays for the tempo chosen, under Tap along; nil
    /// without beats found. When it can't play that tempo (more than a BPM
    /// off what it plays), what it plays instead, and what to make of it:
    /// a tempo near the beats found is most likely taps that rushed or
    /// dragged.
    func clickLine(isOn: Bool) -> String? {
        guard let foundBeatsBPM, let chosen = chosenTempo else { return nil }
        guard isOn else { return "Tick Click to hear the tempo chosen against the song." }
        guard !ClickGrid.canPlay(chosen, onBeatsAt: foundBeatsBPM) else {
            return "The click plays \(Self.shown(chosen))."
        }
        let plays = Int(
            ClickGrid(fullSpeedBPM: chosen, foundBPM: foundBeatsBPM)
                .tempoBPM(ofFound: foundBeatsBPM).rounded())
        let instead =
            plays == Int(foundBeatsBPM.rounded())
            ? "the beats found, \(plays) BPM" : "\(plays) BPM, on the beats found"
        // A tab's tempo near the beats: the footer says what to choose.
        guard roundingNote == nil else {
            return "The click can't play \(chosen): it plays \(instead)."
        }
        let cant = "The click plays \(instead): it can't play \(chosen)."
        guard Self.nearestShare(of: foundBeatsBPM, to: chosen) == plays else {
            return cant + " Choose the tempo listed that \(Self.onceAFoot)."
        }
        return cant + " Clicking once each time your foot lands? \(howToGet(plays).capitalized) "
            + "\(plays). If not, keep \(chosen)."
    }

    /// How a person gets `bpm`: "choose" a tempo a row lists, the song's,
    /// a correction offered or their own, or else "type" it.
    private func howToGet(_ bpm: Int) -> String {
        let listed =
            [tempo.fullSpeed] + (tempo.offered + [own].compactMap(\.self)).map(tempo.tempo(of:))
        return listed.contains(bpm) ? "choose" : "type"
    }

    /// The tempo of a third, half, all, twice or three times the beats
    /// found at `foundBPM` nearest `bpm`, by how many times faster or
    /// slower.
    private static func nearestShare(of foundBPM: Double, to bpm: Int) -> Int? {
        [1.0 / 3, 0.5, 1, 2, 3].map { foundBPM * $0 }
            .min { abs(log($0 / Double(bpm))) < abs(log($1 / Double(bpm))) }
            .map { Int($0.rounded()) }
    }

    /// For a tempo typed near the one estimated: a tab's tempo is often
    /// rounded, a guess, or another recording's, so the recording's own
    /// is the better measure. Where the beats found settle it
    /// (``ClickGrid/tempoSettling(_:near:onBeatsAt:within:)``), the tempo
    /// the click plays for both, which may not be the estimate; nil once
    /// the click plays the tempo typed, as its line says.
    private var roundingNote: String? {
        guard isEstimated, case .typed(let typed) = choice, let estimated = tempo.fullSpeed,
            typed != estimated, abs(Double(typed) / Double(estimated) - 1) <= Self.roundingLeeway
        else { return nil }
        let tabs = "A tab's tempo is often rounded, a guess, or from another recording"
        // The click plays the tempo typed, as its line says: the beats agree.
        if let foundBeatsBPM, ClickGrid.canPlay(typed, onBeatsAt: foundBeatsBPM) { return nil }
        guard let foundBeatsBPM,
            let settled = ClickGrid.tempoSettling(
                typed, near: estimated, onBeatsAt: foundBeatsBPM, within: Self.roundingLeeway),
            TempoCorrection.songTempos.contains(Double(settled))
        else {
            return "Estimated at \(estimated) BPM by listening. \(tabs): keep \(estimated) "
                + "unless you're sure of \(typed)."
        }
        let beats =
            settled == Int(foundBeatsBPM.rounded())
            ? "The beats found come at \(settled) BPM."
            : "The click plays \(settled) BPM, on the beats found."
        return "\(beats) \(tabs): \(howToGet(settled)) \(settled) to match this recording."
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
