import PracticeVocabulary
import Theory

/// A song's settings as the player's mix holds its strips.
extension SongSettings {
    /// The settings of `mix` and the rest.
    public init(
        mix: MixSettings, speed: Double, keyShift: KeyShift, correctsTuning: Bool,
        click: SongClickSetting = SongClickSetting()
    ) {
        self.init()
        strips = Dictionary(uniqueKeysWithValues: Stem.allCases.map { ($0, mix[$0]) })
        self.speed = speed
        self.keyShift = keyShift
        self.correctsTuning = correctsTuning
        self.click = click
    }

    /// The strips applied to `mix`, keeping its stored gain.
    public func apply(to mix: MixSettings) -> MixSettings {
        var result = mix
        for stem in Stem.allCases {
            if let strip = strips[stem] { result[stem] = strip }
        }
        return result
    }
}
