import Theory

/// How a song was last set up in the player: each stem's fader strip, the
/// speed, the key and tuning correction, and the click, so reopening it
/// restores "no guitar, 75%" without rebuilding it (#29).
public struct SongSettings: Equatable, Sendable {
    /// Each stem's strip; a stem with none plays at ``StemSettings``'
    /// defaults.
    public var strips: [Stem: StemSettings] = [:]
    /// The playback speed; 1 is as recorded.
    public var speed = 1.0
    /// How far the song is moved from its recorded key.
    public var keyShift = KeyShift.none
    /// Whether the recording is tuned to the pitch of A the app tunes to
    /// (Match Your Tuner): A = 440 Hz unless changed in Settings ›
    /// Advanced. Exported mixes are tuned to A = 440 Hz either way.
    public var correctsTuning = true
    /// The click on the song's own beats, on or off, and how loud. Its bar
    /// is the song's, the same for everyone (``SongBar``).
    public var click = SongClickSetting()

    /// The speeds the player's slider offers, down to a quarter for a fast
    /// passage learned note by note.
    public static let speedRange = 0.25...1.25

    /// The defaults: everything as recorded.
    public init() {}

    /// What the settings keep, in plain words, as a song's part: "Harbor
    /// Road's mix, speed and key setting".
    public static let whatItKeeps = "mix, speed and key setting"

    /// All a person sets up of a song, these settings and the chord
    /// shapes, rigs and tab part kept beside them, in plain words, as
    /// every list of a person's setup says it. "The Key you set", as the
    /// song's own key may be listed beside it.
    public static let eachPersonsSetup =
        "mix, speed, the Key you set, the click, Match Your Tuner, chord shapes, rigs and tab part"

    /// These settings with what `changed` changed since `earlier`: a
    /// change made while these couldn't be read, kept over them once they
    /// are.
    public func applying(
        changesIn changed: SongSettings, since earlier: SongSettings
    )
        -> SongSettings
    {
        var kept = self
        for stem in Stem.allCases where changed.strip(stem) != earlier.strip(stem) {
            kept.strips[stem] = changed.strip(stem)
        }
        if changed.speed != earlier.speed { kept.speed = changed.speed }
        if changed.keyShift != earlier.keyShift { kept.keyShift = changed.keyShift }
        if changed.correctsTuning != earlier.correctsTuning {
            kept.correctsTuning = changed.correctsTuning
        }
        if changed.click != earlier.click { kept.click = changed.click }
        return kept
    }

    /// The strip `stem` plays with: its own, or the defaults.
    private func strip(_ stem: Stem) -> StemSettings { strips[stem] ?? StemSettings() }

    /// What changed since `earlier`, in plain words, as a song's part:
    /// "speed", "mix and speed". Nil when nothing did.
    public func changes(since earlier: SongSettings) -> String? {
        let changed = [
            ("mix", Stem.allCases.contains { strip($0) != earlier.strip($0) }),
            ("speed", speed != earlier.speed),
            ("key setting", keyShift != earlier.keyShift),
            ("Match Your Tuner setting", correctsTuning != earlier.correctsTuning),
            ("click", click != earlier.click),
        ].filter(\.1).map(\.0)
        guard let last = changed.last else { return nil }
        guard changed.count > 1 else { return last }
        return changed.dropLast().joined(separator: ", ") + " and " + last
    }
}
