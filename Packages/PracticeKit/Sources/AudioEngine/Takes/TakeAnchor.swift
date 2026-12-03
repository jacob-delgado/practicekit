/// Which song frame was heard when: published by the render thread each
/// block, so a recording can be placed against the song it answered.
public struct TakeAnchor: Equatable, Sendable {
    /// When the song frame left the app for the speakers, in host seconds.
    public let hostSeconds: Double
    /// The song frame heard then.
    public let source: Double
    /// The speed the song was playing at.
    public let speed: Double
    /// The song's samples per second.
    public let sampleRate: Double

    /// Song frame `source` heard at `hostSeconds`, playing at `speed`.
    public init(hostSeconds: Double, source: Double, speed: Double, sampleRate: Double) {
        self.hostSeconds = hostSeconds
        self.source = source
        self.speed = speed
        self.sampleRate = sampleRate
    }

    /// The song frame heard at `host` seconds, if the song played on
    /// steadily from the anchor.
    public func source(atHost host: Double) -> Double {
        source + (host - hostSeconds) * sampleRate * speed
    }

    /// Where a take whose first sample reached the app at `capturedAt` host
    /// seconds belongs in the song: what was coming out of the app when the
    /// person heard it, `outputLatency` before they heard it and
    /// `inputLatency` before the sound of their playing reached the app.
    public static func sourceStart(
        capturedAt: Double, inputLatency: Double, outputLatency: Double, anchor: TakeAnchor
    ) -> Int {
        Int(anchor.source(atHost: capturedAt - inputLatency - outputLatency).rounded())
    }
}
