import Observation
import Tuner

/// The input the tuner's screens share, as ``TunerListening`` counts
/// them: started once, for the first screen to open, once the microphone
/// may be heard, and stopped as the last closes, or as its start fails;
/// started again as its device changes under it, or Settings chooses
/// another of its inputs. Started twice without a stop, ``LiveInput``
/// would tap its input over its tap, which the input refuses: the tuner
/// would say no input is connected.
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
    /// Where the screens' blocks go, kept from the start that heard the
    /// input for one after its device changes.
    @ObservationIgnored private var receive: (@Sendable ([Float], Double) -> Void)?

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
        self.receive = receive
        try startSource(receive: receive)
    }

    /// Starts the source for the start going on, and answers it.
    private func startSource(
        receive: @escaping @Sendable ([Float], Double) -> Void
    ) throws(TunerListening.Refusal) {
        do {
            try source.start(receive: receive) { [weak self] in self?.startAgain() }
        } catch {
            // What the start began goes with it: the next start would tap
            // the input over its tap.
            source.stop()
            return try listening.couldNotListen(.noInput)
        }
        try listening.inputStarted()
    }

    /// The source's device changed under it, and it stopped, or Settings
    /// chose another of its inputs: heard, or with no input to hear, it
    /// starts again on the device and input there are now, or says there
    /// is none.
    private func startAgain() {
        guard listening.deviceChanged() == .restartsTheInput, let receive else { return }
        source.stop()
        do {
            try startSource(receive: receive)
        } catch {
            // Can't come: the change left a start going on, and nothing
            // ran between to answer it.
        }
    }

    /// Settings chose another input (an audio interface's input 2): heard,
    /// or with no input to hear, it starts again on that one, as after a
    /// device change; else the next start hears it.
    public func inputChannelChanged() {
        startAgain()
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
