/// One of the coach's suggestions, as the journal keeps it when the
/// person takes it: an entry of a catalog in code, whose words are
/// composed as they are read, so rewording one never changes what was
/// taken. An entry that has shipped is never removed or renamed.
public enum CoachSuggestion: String, Sendable, CaseIterable {
    /// Slow the song down by an amount: "Slow down 8 BPM."
    case slowDownBy
    /// Slow down with no song to slow: "Slow down until it's clean."
    case slowDownUntilClean
    /// Loop less of the song: "Make the loop smaller: two bars around the
    /// change."
    case smallerLoop
    /// Practice less with no song to loop: "Practice just the hard part: a
    /// few notes around it."
    case justTheHardPart
    /// "Hear it first, then try again."
    case hearItFirst
    /// "Find what breaks before the next try."
    case findWhatBreaks
    /// "Use the least pressure that still rings."
    case leastPressure
    /// "Drop your shoulders and shake your hands out."
    case dropYourShoulders
    /// Slow down, for tension: "Slow down."
    case slowDown
    /// "Sharp pain, numbness or an aching wrist: stop for today."
    case stopForPain

    /// Whether it slows the playing down, whatever its words: what
    /// Progress notices after it.
    public var isSlowingDown: Bool {
        switch self {
        case .slowDownBy, .slowDownUntilClean, .slowDown: true
        default: false
        }
    }

    /// Its words, with the amount `slowDownBy` slowed by when it is
    /// known: "Slow down 8 BPM.", or "Slow down." without one.
    public func words(slowDownBPM: Int? = nil) -> String {
        switch self {
        case .slowDownBy: slowDownBPM.map { "Slow down \($0) BPM." } ?? "Slow down."
        case .slowDownUntilClean: "Slow down until it's clean."
        case .smallerLoop: "Make the loop smaller: two bars around the change."
        case .justTheHardPart: "Practice just the hard part: a few notes around it."
        case .hearItFirst: "Hear it first, then try again."
        case .findWhatBreaks: "Find what breaks before the next try."
        case .leastPressure: "Use the least pressure that still rings."
        case .dropYourShoulders: "Drop your shoulders and shake your hands out."
        case .slowDown: "Slow down."
        case .stopForPain: "Sharp pain, numbness or an aching wrist: stop for today."
        }
    }
}
