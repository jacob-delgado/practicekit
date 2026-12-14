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
