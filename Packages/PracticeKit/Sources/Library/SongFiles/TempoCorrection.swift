/// A correction to a song's found tempo. Tempo detection often lands on
/// half or double the felt tempo, and in 6/8 or 12/8 on the eighth notes,
/// three to a felt beat; tapping along gives the tempo outright.
public enum TempoCorrection: Hashable, Sendable {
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

extension TempoCorrection {
    /// The tempos a song's beat can have, in BPM, for the corrections
    /// offered and the taps taken alike: from a slow ballad's 40 to the
    /// metronome's fastest, 240, so the click can always play it. Past
    /// that is eighth notes, below it half notes.
    public static let songTempos: ClosedRange<Double> = 40...240

    /// Halve, Double, A third and Three times: those that give a tempo in
    /// ``songTempos`` for `bpm`, the tempo found; none without one.
    public static func offered(for bpm: Double?) -> [TempoCorrection] {
        [.halve, .double, .third, .triple].filter {
            $0.corrected(bpm).map(songTempos.contains) == true
        }
    }

    /// The tempo tapped along with the song while it plays at `speed` (1 is
    /// full speed): `heardBPM`, as tapped, taken back to full speed and
    /// rounded to a whole BPM; nil outside ``songTempos``, as a held key's
    /// taps are.
    public static func tapped(_ heardBPM: Double, atSpeed speed: Double) -> TempoCorrection? {
        let tempo = (heardBPM / speed).rounded()
        return songTempos.contains(tempo) ? .tapped(bpm: tempo) : nil
    }
}
