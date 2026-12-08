/// A correction to a song's found tempo. Tempo detection often lands on
/// half or double the felt tempo, and in 6/8 or 12/8 on the eighth notes,
/// three to a felt beat; tapping along gives the tempo outright.
public enum TempoCorrection: Equatable, Sendable {
    /// Half the found tempo.
    case halve
    /// Twice the found tempo.
    case double
    /// A third of the found tempo: eighth notes counted in 6/8 or 12/8.
    case third
    /// Three times the found tempo.
    case triple
    /// The tempo tapped along with the song, in BPM.
    case tapped(bpm: Double)

    /// The tempo the correction gives for `bpm`, the tempo found; nil when
    /// there is none to correct and the correction needs one.
    public func corrected(_ bpm: Double?) -> Double? {
        switch self {
        case .halve: bpm.map { $0 / 2 }
        case .double: bpm.map { $0 * 2 }
        case .third: bpm.map { $0 / 3 }
        case .triple: bpm.map { $0 * 3 }
        case .tapped(let tapped): tapped
        }
    }
}
