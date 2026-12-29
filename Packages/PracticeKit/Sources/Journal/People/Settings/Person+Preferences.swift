import Foundation
import PracticeVocabulary
import Theory

extension Person {
    /// How a person set the app up, theirs on every Mac screen they
    /// practice at: one value, read whole and written a field at a time
    /// (``Journal/updatePreferences(of:at:_:)``). Its defaults are the
    /// app's, for someone who changed nothing.
    public struct Preferences: Equatable, Sendable {
        /// Light, dark, or as the Mac is.
        public enum Appearance: String, CaseIterable, Sendable {
            /// As the Mac is set.
            case system
            /// Always light.
            case light
            /// Always dark.
            case dark
        }

        /// Light, dark, or as the Mac is.
        public var appearance = Appearance.system
        /// The input of the Mac's sound input that hears the guitar.
        public var guitarInput = InputChannel.first
        /// Whether a session chimes when a step's time is up.
        public var playsStepChime = true
        /// Whether a long session plans a break.
        public var plansBreaks = true
        /// Whether the first window opens on the tuner.
        public var opensOnTuner = true
        /// The song's volume against the guitar, from silent, 0, to as
        /// recorded, 1.
        public var songVolume = 1.0
        /// Whether a loop plays a bar of clicks before it starts again.
        public var loopLeadInBar = false
        /// Seconds of rest before a loop starts again.
        public var loopRestSeconds = 0.0
        /// Whether Play's looper is open.
        public var showsLooper = false
        /// Whether Play's knobs are drawn as sliders.
        public var rigControlsAsSliders = false
        /// The pitch of A the app tunes to, in hertz.
        public var pitchOfAHertz = 440.0
        /// Whether the Journal page shows what its block's weeks show.
        public var showsBlockKey = false
        /// The Theory chapter Learn opens on; nil for the one their path
        /// is in.
        public var theoryView: TheoryLesson.Chapter?
        /// The sound input they chose; nil for the Mac's own. Chosen with
        /// ``Journal/chooseSoundDevice(_:as:of:at:)``.
        public internal(set) var inputDevice: ChosenSoundDevice?
        /// The sound output they chose; nil for the Mac's own.
        public internal(set) var outputDevice: ChosenSoundDevice?

        /// The app's defaults.
        public init() {}
    }

    /// A sound device as a person chose it: Core Audio's UID, which finds
    /// it again, and the name and model it had, which say it while it
    /// isn't connected.
    public struct ChosenSoundDevice: Equatable, Sendable {
        /// Core Audio's UID for it.
        public let uid: String
        /// Its name, as Core Audio said it when last chosen.
        public let name: String
        /// Core Audio's model UID, where it has one.
        public let modelUID: String?

        /// The device `uid`, called `name`, of the model `modelUID`.
        public init(uid: String, name: String, modelUID: String?) {
            self.uid = uid
            self.name = name
            self.modelUID = modelUID
        }
    }

    /// Which of a person's sound devices a choice is.
    public enum SoundDeviceRole: Sendable {
        /// The device the guitar is heard through.
        case input
        /// The device the app plays through.
        case output
    }
}
