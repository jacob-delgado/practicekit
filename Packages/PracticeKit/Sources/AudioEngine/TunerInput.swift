import Observation
import Tuner

/// The input the tuner's screens share, as ``TunerListening`` counts
/// them: started once, for the first screen to open, once the microphone
/// may be heard, and stopped as the last closes, or as its start fails.
/// Started twice without a stop, ``LiveInput`` would put a second tap on
/// its input, which crashes the app.
@MainActor
@Observable
public final class TunerInput {
    /// What the screens open hear through the input, and how many there
    /// are.
    public private(set) var listening: TunerListening
    @ObservationIgnored private let source: any SampleSource
    /// Whether `source` may be heard: whether the person allows the
    /// microphone, asked the first time.
    @ObservationIgnored private let mayListen: @MainActor () async -> Bool

    /// The input `source`, heard once `mayListen` says so, the screens
    /// hearing it as `listening` says: closed, but in a preview, which
    /// shows a reading already heard.
    public init(
        source: any SampleSource, mayListen: @escaping @MainActor () async -> Bool,
        listening: TunerListening = .closed(lastFailure: nil)
    ) {
        self.source = source
        self.mayListen = mayListen
        self.listening = listening
    }

    /// A screen opened: when it starts the input, ``start(receive:)``
    /// follows.
    public func open() -> TunerListening.Opening {
        listening.open()
    }

    /// Starts the input for the screens open, its blocks delivered to
    /// `receive`, once the microphone may be heard: unless every screen
    /// closed while it was asked for, or another start heard the input
    /// first. A refusal is of an answer to the start, which it checks is
    /// still going on: a mistake.
    public func start(
        receive: @escaping @Sendable ([Float], Double) -> Void
    ) async throws(TunerListening.Refusal) {
        let allowed = await mayListen()
        guard listening.isStarting else { return }
        guard allowed else { return try listening.couldNotListen(.microphoneNotAllowed) }
        do {
            try source.start(receive: receive)
        } catch {
            // What the start began goes with it: the next start would tap
            // the input over its tap.
            source.stop()
            return try listening.couldNotListen(.noInput)
        }
        try listening.inputStarted()
    }

    /// A screen closed: the input stops with the last. Refused with none
    /// open, as each open has one close.
    public func close() throws(TunerListening.Refusal) {
        guard try listening.close() == .stopsTheInput else { return }
        source.stop()
    }

    /// The input heard `reading`, or no note; refused unless listening,
    /// as a block sent before the input stopped can come after.
    public func heard(_ reading: TunerReading?) throws(TunerListening.Refusal) {
        try listening.heard(reading)
    }
}
