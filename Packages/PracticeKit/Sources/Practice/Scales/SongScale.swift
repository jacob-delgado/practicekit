import Theory

/// A song's own scale, offered beside the path, never in its place: the
/// key the person confirmed for the song, as its saved Key shift plays
/// it, in the path's shape when the path has that scale, else position 1.
public struct SongScale: Hashable, Sendable {
    /// The song's name: "Harbor Road".
    public let songName: String
    /// The scale step that practices it.
    public let step: ScaleStep

    /// The scale of `songName` in `confirmed`, played shifted by `shift`;
    /// nil without a confirmed key, or in a mode the scale step doesn't
    /// drill.
    public init?(
        songName: String, confirmed: ModalScale?, shift: KeyShift,
        path: [ScaleStep] = ScalePath.beginner
    ) {
        guard let played = confirmed?.shifted(by: shift), let type = played.mode.scaleType else {
            return nil
        }
        self.songName = songName
        step = ScalePath.step(practicing: Scale(key: played.home, type: type), path: path)
    }

    /// "The Song's Scale (G Mixolydian)": what choosing it is called, beside
    /// the song's name, which a long title would cut short.
    public var offer: String { "The Song's Scale (\(step.scale.name))" }

    /// What the scale step says of the song while practicing `practiced`:
    /// that it is the song's scale, in any shape, or where to find it.
    public func line(practicing practiced: ScaleStep) -> String {
        practiced.scale == step.scale
            ? "The scale of \(songName)'s key."
            : "\(songName) is in \(step.scale.name): next time, Choose Scale on Today offers it."
    }

    /// The modes advice where the song's own scale is a mode, and what to
    /// play meanwhile: its home's pentatonic, every note of which is in
    /// the mode. "…  Until then, G major pentatonic fits Harbor Road."
    /// Nil for a major or minor scale, or once `stillToDo` is.
    public func beforeModes(stillToDo: String?) -> String? {
        guard let stillToDo, let mode = step.scale.type.mode, !mode.isYardstick else { return nil }
        let pentatonic = Scale(
            key: step.scale.key, type: mode.isMajor ? .majorPentatonic : .minorPentatonic)
        return "\(stillToDo) Until then, \(pentatonic.name) fits \(songName)."
    }
}
