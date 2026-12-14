/// How sure the app is of a song's tempo, which says whether a tempo of
/// the song is said with "about": one found on import can be off by as
/// much as half or double until the person confirms or corrects it.
public enum TempoCertainty: Equatable, Sendable {
    /// Confirmed or corrected by the person; or not a song's, as the
    /// click's tempo is exact.
    case known
    /// As found on import, neither confirmed nor corrected.
    case estimated

    /// `bpm` as said: "about 92 BPM" while estimated, else "92 BPM".
    public func said(_ bpm: Int) -> String { about + "\(bpm) BPM" }

    /// "about " while estimated, before a tempo of the song; nothing once
    /// known.
    var about: String {
        switch self {
        case .known: ""
        case .estimated: "about "
        }
    }
}
