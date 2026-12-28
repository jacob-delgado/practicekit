/// What the tuner hears, and how many screens show it: the Tuner window,
/// the tuner the app opens on and a session's Tune step share one input.
/// The first to open starts it, once, however many open while the
/// microphone is asked for; it stops only as the last closes, so a screen
/// still open never shows a tuner that hears nothing, and a start answered
/// after every screen closed leaves the microphone off. One value, so the
/// screens never show a problem while the tuner hears. An input whose
/// device changes under it, as an audio interface is plugged in or out,
/// starts again (``deviceChanged()``), never showing its last reading for
/// good.
///
/// A screen opens as its view appears (the app's `TunerView`, in
/// `onAppear`) and closes as it disappears (`onDisappear`); a window
/// behind another stays open. Every open needs exactly one close: screens
/// are counted, not told apart, so one closed twice would close another's.
public enum TunerListening: Equatable, Sendable {
    /// No screen shows the tuner, and the input is off; why the last start
    /// failed, if it did, is still said, as a screen opening again shows it
    /// until its own start is answered.
    case closed(lastFailure: Failure?)
    /// `screens` open and the input starting for them, the microphone
    /// asked for; why the last start failed, if one did, is said meanwhile.
    case starting(screens: Int, lastFailure: Failure?)
    /// `screens` open, hearing; the latest reading, while a note sounds.
    case listening(screens: Int, reading: TunerReading?)
    /// `screens` open and the input off: its start failed, for `failure`.
    case unavailable(screens: Int, Failure)

    /// What a screen opening does to the shared input.
    public enum Opening: Equatable, Sendable {
        /// Starts it: no screen heard it or was starting it.
        case startsTheInput
        /// Shares it: it is heard, or starting, for a screen open already.
        case sharesTheInput
    }

    /// What a screen closing does to the shared input.
    public enum Closing: Equatable, Sendable {
        /// Stops it: the last screen closed while it was heard.
        case stopsTheInput
        /// Leaves it as it is: heard for a screen still open, or off,
        /// never started or its start failed.
        case leavesTheInput
    }

    /// What the input's device changing under it does to the shared
    /// input.
    public enum DeviceChange: Equatable, Sendable {
        /// Starts it again, on the device there is now: it was heard, or
        /// there was no input to hear.
        case restartsTheInput
        /// Leaves it as it is: off, starting already, or refused the
        /// microphone, which no device puts right.
        case leavesTheInput
    }

    /// Why a change of what the screens hear wasn't taken.
    public enum Refusal: Error, Equatable, Sendable {
        /// No screen is open to close: each open has had its close.
        case noScreenOpen
        /// No start is going on to answer: the last screen closed while
        /// it was asked for, or another start answered first.
        case noStartGoingOn
        /// The input isn't heard.
        case notListening
    }

    /// Why the input couldn't start.
    public enum Failure: Equatable, Sendable {
        /// The person hasn't let the app use the microphone.
        case microphoneNotAllowed
        /// No sound input is connected, or none is chosen.
        case noInput
    }

    /// Whether a start is still to go on: a screen is open, and no other
    /// start has heard the input or failed since this one began.
    public var isStarting: Bool {
        if case .starting = self { true } else { false }
    }

    /// Whether the input is heard.
    public var isListening: Bool {
        if case .listening = self { true } else { false }
    }

    /// The latest reading while listening.
    public var reading: TunerReading? {
        if case .listening(_, let reading) = self { reading } else { nil }
    }

    /// Why the screens can't hear the guitar, if they can't: the last
    /// start failed, and none has heard since.
    public var failure: Failure? {
        switch self {
        case .closed(let failure), .starting(_, let failure): failure
        case .unavailable(_, let failure): failure
        case .listening: nil
        }
    }

    /// A screen opens; it starts the input when none heard it or was
    /// starting it, as at first or after a start failed.
    public mutating func open() -> Opening {
        switch self {
        case .closed(let failure):
            self = .starting(screens: 1, lastFailure: failure)
            return .startsTheInput
        case .unavailable(let screens, let failure):
            self = .starting(screens: screens + 1, lastFailure: failure)
            return .startsTheInput
        case .starting(let screens, let failure):
            self = .starting(screens: screens + 1, lastFailure: failure)
            return .sharesTheInput
        case .listening(let screens, let reading):
            self = .listening(screens: screens + 1, reading: reading)
            return .sharesTheInput
        }
    }

    /// A screen closes; the input stops as the last closes while it is
    /// heard. The last closing while it starts leaves it off with nothing
    /// to stop; with none open, a close is refused.
    public mutating func close() throws(Refusal) -> Closing {
        switch self {
        case .closed:
            throw .noScreenOpen
        case .starting(let screens, let failure):
            self =
                screens > 1
                ? .starting(screens: screens - 1, lastFailure: failure)
                : .closed(lastFailure: failure)
            return .leavesTheInput
        case .unavailable(let screens, let failure):
            self =
                screens > 1
                ? .unavailable(screens: screens - 1, failure) : .closed(lastFailure: failure)
            return .leavesTheInput
        case .listening(let screens, let reading):
            guard screens > 1 else {
                self = .closed(lastFailure: nil)
                return .stopsTheInput
            }
            self = .listening(screens: screens - 1, reading: reading)
            return .leavesTheInput
        }
    }

    /// The start going on heard the input, nothing sounding yet; with
    /// none going on, refused.
    public mutating func inputStarted() throws(Refusal) {
        guard case .starting(let screens, _) = self else { throw .noStartGoingOn }
        self = .listening(screens: screens, reading: nil)
    }

    /// The start going on failed, for `failure`; with none going on,
    /// refused.
    public mutating func couldNotListen(_ failure: Failure) throws(Refusal) {
        guard case .starting(let screens, _) = self else { throw .noStartGoingOn }
        self = .unavailable(screens: screens, failure)
    }

    /// The input's device changed under it (an audio interface plugged
    /// in or out, another input chosen in System Settings), which stops
    /// what it heard, or Settings chose another of the device's inputs:
    /// heard, it starts again for the screens open, its reading gone,
    /// rather than showing the last one for good; with no input to hear,
    /// the device there is now is tried. Anything else is left as it is,
    /// every state answering.
    public mutating func deviceChanged() -> DeviceChange {
        switch self {
        case .listening(let screens, _):
            self = .starting(screens: screens, lastFailure: nil)
            return .restartsTheInput
        case .unavailable(let screens, .noInput):
            self = .starting(screens: screens, lastFailure: .noInput)
            return .restartsTheInput
        case .closed, .starting, .unavailable(_, .microphoneNotAllowed):
            return .leavesTheInput
        }
    }

    /// The input heard `reading`, or no note; refused unless listening.
    public mutating func heard(_ reading: TunerReading?) throws(Refusal) {
        guard case .listening(let screens, _) = self else { throw .notListening }
        self = .listening(screens: screens, reading: reading)
    }
}
