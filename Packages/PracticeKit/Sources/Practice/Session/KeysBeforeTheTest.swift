import Theory

/// Where Key was before each step's song was set up for a run that tests
/// it, in the song's own key, to give back after: kept by the session,
/// not by the player showing the song, which another screen closes and
/// coming back opens anew. A set-up again with Key already the song's own
/// keeps where it was before the first.
public struct KeysBeforeTheTest: Equatable, Sendable {
    private var kept: [Int: KeyShift] = [:]
    private var given: [Int: KeyShift] = [:]

    /// None kept, as a session starts.
    public init() {}

    /// Notes that the set-up on `step` moved Key from `key` to the song's
    /// own; nothing when Key was the song's own already.
    public mutating func setUp(from key: KeyShift, onStep step: Int) {
        guard key != .none else { return }
        kept[step] = key
        given[step] = nil
    }

    /// Where Key was before the set-up on `step`, still to give back; nil
    /// when the set-up didn't move it, or it was given back.
    public func before(onStep step: Int) -> KeyShift? { kept[step] }

    /// Gives back where Key was, as the run on `step` is played or the
    /// step is left, Key now at `now`: the Key to set, once, while Key is
    /// still the song's own; nil when none is kept, or when the person
    /// moved Key since, which stays.
    public mutating func giveBack(onStep step: Int, keyNow now: KeyShift) -> KeyShift? {
        guard let key = kept.removeValue(forKey: step), now == .none else { return nil }
        given[step] = key
        return key
    }

    /// The Key given back on `step`, to say so; nil when none was.
    public func givenBack(onStep step: Int) -> KeyShift? { given[step] }
}

extension KeysBeforeTheTest {
    /// What the set-up says of Key moved back from `before` to the song's
    /// own, `recorded` when known, in frets as the Key control counts:
    /// "Key was up 1 fret (B♭ minor): the band plays in its own key, A
    /// minor, for the cold run.", then what to undo on the guitar. An
    /// octave changes no key, so asks nothing of the guitar.
    public static func movedSaid(from before: KeyShift, recorded: ModalScale?) -> String {
        let own = HeardKey(recorded: recorded, shift: .none).heardName.map { ", \($0)," } ?? ""
        let plays = "the band plays in its own key\(own) for the cold run."
        guard !before.isAnOctave else { return "Key was \(moved(before, recorded)): \(plays)" }
        return "Key was \(moved(before, recorded)): \(plays) "
            + "If you tuned or put a capo on to match, undo that first."
    }

    /// What the coach says of Key given back at `key` after the cold run:
    /// "Key is back up 1 fret (B♭ minor), as you had it: tune or move your
    /// capo back to match."; an octave asks nothing of the guitar.
    public static func backSaid(_ key: KeyShift, recorded: ModalScale?) -> String {
        let back = "Key is back \(moved(key, recorded)), as you had it"
        return key.isAnOctave ? back + "." : back + ": tune or move your capo back to match."
    }

    /// "up 1 fret (B♭ minor)", "down 2 frets", "an octave up".
    private static func moved(_ key: KeyShift, _ recorded: ModalScale?) -> String {
        guard !key.isAnOctave else { return key.said ?? "" }
        let heard = HeardKey(recorded: recorded, shift: key)
        return heard.move + (heard.heardName.map { " (\($0))" } ?? "")
    }
}

extension KeyShift {
    /// Whether it moves the song a whole octave, which keeps its key.
    fileprivate var isAnOctave: Bool { semitones.magnitude == 12 }
}
