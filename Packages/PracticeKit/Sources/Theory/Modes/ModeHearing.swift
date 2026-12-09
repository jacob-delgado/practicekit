/// How a Which Mode card is heard this time: on which home, and through
/// the scale or the mode's chords. Drawn afresh for each showing, so
/// neither the home nor the sound tells the cards apart: only the ear can.
public struct ModeHearing: Hashable, Sendable {
    /// What plays over the drone.
    public enum Sound: CaseIterable, Hashable, Sendable {
        /// The scale, up and back down.
        case scale
        /// The mode's backing chords, home and the chord that gives it away.
        case chords
    }

    /// The home the drone holds.
    public let home: PitchClass
    /// What plays over it.
    public let sound: Sound

    /// `sound` over a drone on `home`.
    public init(home: PitchClass, sound: Sound) {
        self.home = home
        self.sound = sound
    }

    /// A hearing on any home but `last`, the one just heard, through
    /// either sound.
    public static func draw(
        after last: PitchClass, using generator: inout some RandomNumberGenerator
    ) -> ModeHearing {
        let homes = (0..<12).map(PitchClass.init).filter { $0 != last }
        let home = homes.randomElement(using: &generator) ?? PitchClass(0)
        let sound = Sound.allCases.randomElement(using: &generator) ?? .scale
        return ModeHearing(home: home, sound: sound)
    }
}
