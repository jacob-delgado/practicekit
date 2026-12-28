import Foundation

/// A guitar rig (docs/design.md, *Play*): a pedalboard of Gate, Drive, Echo
/// and Room into an amp and cabinet. Knobs go from 0 (off) to 10, as on
/// hardware; a rig is a value the app saves and recalls.
public struct Rig: Codable, Equatable, Sendable, Identifiable {
    /// A noise gate: quiets the hum between notes.
    public struct Gate: Codable, Equatable, Sendable {
        /// Whether the pedal is on.
        public var isOn = false
        /// How quiet a sound must be to be shut off.
        public var threshold = 3.0
    }

    /// An overdrive pedal before the amp.
    public struct Drive: Codable, Equatable, Sendable {
        /// Whether the pedal is on.
        public var isOn = false
        /// How hard it drives, how bright, and how loud.
        public var drive = 5.0, tone = 5.0, level = 5.0
    }

    /// The amp head's controls.
    public struct Amp: Codable, Equatable, Sendable {
        /// How hard the amp is pushed, and its three tone controls.
        public var gain = 3.0, bass = 5.0, middle = 5.0, treble = 5.0
    }

    /// The speaker cabinet the amp plays through.
    public enum Cabinet: String, Codable, CaseIterable, Sendable {
        /// A small open-back 1×12: bright and loose.
        case open1x12
        /// A closed 4×12: tight lows, rolled-off highs.
        case closed4x12
        /// No cabinet: the amp's sound straight.
        case direct
    }

    /// A delay pedal.
    public struct Echo: Codable, Equatable, Sendable {
        /// Whether the pedal is on.
        public var isOn = false
        /// How long between repeats, how many repeats, and how loud.
        public var time = 4.0, feedback = 3.0, mix = 3.0
    }

    /// A reverb pedal.
    public struct Room: Codable, Equatable, Sendable {
        /// Whether the pedal is on.
        public var isOn = true
        /// How big the room sounds, and how much of it.
        public var size = 3.0, mix = 2.0
    }

    /// Its identity, for saving.
    public var id = UUID()
    /// Its name ("Clean", "Crunch").
    public var name: String
    /// The pedals.
    public var gate = Gate(), drive = Drive(), echo = Echo(), room = Room()
    /// The amp and cabinet.
    public var amp = Amp(), cabinet = Cabinet.open1x12
    /// The guitar's level into the rig, 0 to 10.
    public var guitarVolume = 7.0

    /// A rig named `name` with every knob at its default.
    public init(name: String) {
        self.name = name
    }

    /// The four rigs a person starts with, A to D.
    public static var starters: [Rig] {
        var clean = Rig(name: "Clean")
        clean.amp.gain = 2
        var crunch = Rig(name: "Crunch")
        crunch.amp.gain = 6
        crunch.cabinet = .closed4x12
        var lead = Rig(name: "Lead")
        lead.drive.isOn = true
        lead.drive.drive = 7
        lead.amp.gain = 7
        lead.cabinet = .closed4x12
        lead.echo.isOn = true
        var ambient = Rig(name: "Ambient")
        ambient.echo.isOn = true
        ambient.echo.mix = 5
        ambient.room.size = 8
        ambient.room.mix = 5
        return [clean, crunch, lead, ambient]
    }
}
