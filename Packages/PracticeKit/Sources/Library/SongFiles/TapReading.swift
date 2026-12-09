/// What a tempo tapped along with a song says against what Song Tempo
/// lists: the tempo there is, a correction offered, or neither, so the
/// sheet can choose what the taps agree with rather than list a near
/// twin of it.
public enum TapReading: Equatable, Sendable {
    /// Near the song's full speed: the tempo there is looks right.
    case matchesTempo
    /// Near the tempo a correction offered gives.
    case matches(TempoCorrection)
    /// A song's tempo nothing listed is near, in whole BPM at full speed.
    case differs(bpm: Int)
    /// Faster than a song's beat (``TempoCorrection/songTempos``): eighth
    /// notes, say.
    case tooFast
    /// Slower than a song's beat.
    case tooSlow
}

extension TempoCorrection {
    /// What `heardBPM`, tapped along with the song while it plays at
    /// `speed` (1 is full speed), says about `fullSpeed`, its tempo in
    /// whole BPM: worked out at full speed, then outside a song's tempos,
    /// near `fullSpeed` itself, near what a correction in
    /// ``offered(for:)`` gives, or else a tempo of its own.
    public static func reading(
        tapped heardBPM: Double, atSpeed speed: Double, fullSpeed: Int?
    ) -> TapReading {
        let tapped = heardBPM / speed
        let whole = tapped.rounded()
        guard whole <= songTempos.upperBound else { return .tooFast }
        guard whole >= songTempos.lowerBound else { return .tooSlow }
        let isNear = { (bpm: Int) in abs(tapped / Double(bpm) - 1) <= tapLeeway }
        if let fullSpeed, isNear(fullSpeed) { return .matchesTempo }
        let near = offered(for: fullSpeed).first { $0.corrected(fullSpeed).map(isNear) == true }
        return near.map(TapReading.matches) ?? .differs(bpm: Int(whole))
    }

    /// How near a tap must be to a tempo listed, as a share of it, to be
    /// that tempo: a tap or two off at 100 BPM, and far less than the
    /// half or third between one correction and the next.
    private static let tapLeeway = 0.08
}
