/// A song's tempo as Song Tempo changes it: its full speed now, and the
/// tempo found, on import or from its beats, which every correction is
/// worked out from.
public struct CorrectableTempo: Equatable, Sendable {
    /// The full speed, in whole BPM; nil when no tempo was found.
    public let fullSpeed: Int?
    /// The tempo found, on import or from its beats, in whole BPM: the
    /// full speed when it isn't known.
    public let found: Int?

    /// A song at `fullSpeed`, found at `found`, or at `fullSpeed` when the
    /// tempo found isn't known.
    public init(fullSpeed: Int?, found: Int? = nil) {
        self.fullSpeed = fullSpeed
        self.found = found ?? fullSpeed
    }

    /// The tempo `correction` gives, in whole BPM.
    public func tempo(of correction: TempoCorrection) -> Int? {
        correction.corrected(found)
    }

    /// The tempo found, when it isn't the full speed, then Halve, Double,
    /// A third and Three times: those that give a tempo in
    /// ``TempoCorrection/songTempos`` other than the full speed. None
    /// without a tempo.
    public var offered: [TempoCorrection] {
        [.asFound, .halve, .double, .third, .triple].filter {
            guard let tempo = tempo(of: $0) else { return false }
            return tempo != fullSpeed && TempoCorrection.songTempos.contains(Double(tempo))
        }
    }

    /// What typing `bpm` chooses: nil to keep the full speed, the
    /// correction offered that gives it, so one tempo is never listed
    /// twice, or else a tempo of its own, kept within
    /// ``TempoCorrection/songTempos``.
    public func choice(typing bpm: Int) -> TempoCorrection? {
        let songTempos = TempoCorrection.songTempos
        let tempo = Int(min(max(Double(bpm), songTempos.lowerBound), songTempos.upperBound))
        guard tempo != fullSpeed else { return nil }
        return offered.first { self.tempo(of: $0) == tempo } ?? .typed(bpm: tempo)
    }

    /// What `heardBPM`, tapped along with the song while it plays at
    /// `speed` (1 is full speed), says: worked out at full speed, then
    /// outside a song's tempos, within ``matchLeeway`` of the full speed
    /// or a tempo offered, within ``nearLeeway`` of one, or else a tempo
    /// of its own.
    public func reading(tapped heardBPM: Double, atSpeed speed: Double) -> TapReading {
        let tapped = heardBPM / speed
        let whole = tapped.rounded()
        let songTempos = TempoCorrection.songTempos
        guard whole <= songTempos.upperBound else { return .tooFast }
        guard whole >= songTempos.lowerBound else { return .tooSlow }
        let listed: [TempoCorrection?] = (fullSpeed == nil ? [] : [nil]) + offered
        let off = { (listed: TempoCorrection?) -> Double in
            guard let bpm = listed.map(tempo(of:)) ?? fullSpeed else { return .infinity }
            return abs(tapped / Double(bpm) - 1)
        }
        guard let nearest = listed.min(by: { off($0) < off($1) }) else {
            return .differs(bpm: Int(whole))
        }
        if off(nearest) <= Self.matchLeeway {
            return nearest.map(TapReading.matches) ?? .matchesTempo
        }
        if off(nearest) <= Self.nearLeeway { return .near(nearest, bpm: Int(whole)) }
        return .differs(bpm: Int(whole))
    }

    /// How near a steady tap is to a tempo listed, as a share of it, to
    /// be that tempo: sixteen taps are good to about 2%.
    static let matchLeeway = 0.04

    /// How near a tap is to a tempo listed, as a share of it, to be most
    /// likely that tempo rushed or dragged: far less than the half or
    /// third between one tempo listed and the next.
    static let nearLeeway = 0.15
}
