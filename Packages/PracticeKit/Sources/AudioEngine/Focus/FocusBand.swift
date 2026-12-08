/// A register of the song to hear on its own while working out a part by
/// ear: everything outside it is filtered away.
public enum FocusBand: String, CaseIterable, Sendable {
    /// The lows: the bass, the kick and the guitar's low strings, 40 to
    /// 250 Hz.
    case lows
    /// Most of a guitar's notes, piano and voice: 250 Hz to 1 kHz.
    case lowMids
    /// The bite of guitar and voice, and the attack of notes: 1 to 4 kHz.
    case highMids
    /// Cymbals, hi-hat and breath: 4 to 16 kHz.
    case highs

    /// The frequencies kept, in hertz.
    public var range: ClosedRange<Double> {
        switch self {
        case .lows: 40...250
        case .lowMids: 250...1_000
        case .highMids: 1_000...4_000
        case .highs: 4_000...16_000
        }
    }
}
