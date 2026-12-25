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
    /// The click on the song's own beats, on or off, and how loud.
    public var click = SongClickSetting()
    /// Beats in a bar, so the click accents the first: 3 for a waltz.
    public var beatsPerBar = 4
    /// How many clicks after the first played the accent falls, so it
    /// lands on each bar's first beat (Move Accent).
    public var accentOffset = 0

    /// The speeds the player's slider offers, down to a quarter for a fast
    /// passage learned note by note.
    public static let speedRange = 0.25...1.25

    /// The defaults: everything as recorded.
    public init() {}

    /// What the settings keep, in plain words, as a song's part: "Harbor
    /// Road's mix, speed and key setting".
    public static let whatItKeeps = "mix, speed and key setting"

    /// What changed since `earlier`, in plain words, as a song's part:
    /// "speed", "mix and speed". Nil when nothing did.
    public func changes(since earlier: SongSettings) -> String? {
        let changed = [
            ("mix", strips != earlier.strips),
            ("speed", speed != earlier.speed),
            ("key setting", keyShift != earlier.keyShift),
            ("Match Your Tuner setting", correctsTuning != earlier.correctsTuning),
            (
                "click",
                click != earlier.click || beatsPerBar != earlier.beatsPerBar
                    || accentOffset != earlier.accentOffset
            ),
        ].filter(\.1).map(\.0)
        guard let last = changed.last else { return nil }
        guard changed.count > 1 else { return last }
        return changed.dropLast().joined(separator: ", ") + " and " + last
    }
}
