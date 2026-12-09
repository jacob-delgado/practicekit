/// A correction to a song's found tempo. Tempo detection often lands on
/// half or double the felt tempo, and in 6/8 or 12/8 on the eighth notes,
/// three to a felt beat; tapping along, or typing the tempo a tab prints,
/// gives it outright.
public enum TempoCorrection: Hashable, Sendable {
    /// Half the found tempo.
    case halve
    /// Twice the found tempo.
    case double
    /// A third of the found tempo: eighth notes counted in 6/8 or 12/8.
    case third
    /// Three times the found tempo.
    case triple
    /// The tempo tapped along with the song, in whole BPM at full speed.
    case tapped(bpm: Int)
    /// A tempo typed in, as a tab or a chart prints it, in whole BPM.
    case typed(bpm: Int)

    /// The tempo the correction gives for `fullSpeed`, the song's tempo in
    /// whole BPM as it is shown (``SongInfo/fullSpeedBPM``), rounded to a
    /// whole BPM: 92 halves to 46 even when 91.6 was found. Nil when there
    /// is none to correct and the correction needs one.
    public func corrected(_ fullSpeed: Int?) -> Int? {
        switch self {
        case .halve: fullSpeed.map { Self.whole(Double($0) / 2) }
        case .double: fullSpeed.map { $0 * 2 }
        case .third: fullSpeed.map { Self.whole(Double($0) / 3) }
        case .triple: fullSpeed.map { $0 * 3 }
        case .tapped(let tapped): tapped
        case .typed(let typed): typed
        }
    }

    private static func whole(_ bpm: Double) -> Int { Int(bpm.rounded()) }
}

extension TempoCorrection {
    /// The tempos a song's beat can have, in BPM, for the corrections
    /// offered and the taps taken alike: from a slow ballad's 40 to the
    /// metronome's fastest, 240, so the click can always play it. Past
    /// that is eighth notes, below it half notes.
    public static let songTempos: ClosedRange<Double> = 40...240

    /// Halve, Double, A third and Three times: those that give a tempo in
    /// ``songTempos`` for `fullSpeed`, the song's tempo in whole BPM; none
    /// without one.
    public static func offered(for fullSpeed: Int?) -> [TempoCorrection] {
        [.halve, .double, .third, .triple].filter {
            $0.corrected(fullSpeed).map { songTempos.contains(Double($0)) } == true
        }
    }

    /// The tempo tapped along with the song while it plays at `speed` (1 is
    /// full speed): `heardBPM`, as tapped, taken back to full speed and
    /// only then rounded to a whole BPM; nil outside ``songTempos``, as a
    /// held key's taps are.
    public static func tapped(_ heardBPM: Double, atSpeed speed: Double) -> TempoCorrection? {
        let tempo = (heardBPM / speed).rounded()
        return songTempos.contains(tempo) ? .tapped(bpm: Int(tempo)) : nil
    }

    /// What typing `bpm` chooses for a song of `fullSpeed`, its tempo in
    /// whole BPM: nil to keep the tempo it is, the correction offered that
    /// gives it, so one tempo is never listed twice, or else a tempo of its
    /// own, kept within ``songTempos``.
    public static func typed(_ bpm: Int, fullSpeed: Int?) -> TempoCorrection? {
        let tempo = Int(min(max(Double(bpm), songTempos.lowerBound), songTempos.upperBound))
        guard tempo != fullSpeed else { return nil }
        let offered = offered(for: fullSpeed).first { $0.corrected(fullSpeed) == tempo }
        return offered ?? .typed(bpm: tempo)
    }
}
