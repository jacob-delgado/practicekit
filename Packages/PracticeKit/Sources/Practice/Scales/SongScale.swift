import Theory

/// A song's own scale, offered beside the path, never in its place: the
/// key the person confirmed for the song, as its saved Key shift plays
/// it, in the path's shape when the path has that scale, else position 1.
public struct SongScale: Hashable, Sendable {
    /// The song's name: "Harbor Road".
    public let songName: String
    /// The scale step that practices it.
    public let step: ScaleStep
    /// The pentatonic on the song's home where its scale is a mode, to
    /// play while the mode waits for its groundwork: every note of it is
    /// in the mode. Nil for a major or minor scale, where to start already.
    public let pentatonic: PentatonicOffer?

    /// The pentatonic that fits a song in a mode, and what choosing it is
    /// called.
    public struct PentatonicOffer: Hashable, Sendable {
        /// The scale step that practices it.
        public let step: ScaleStep
        /// "The Song's Pentatonic (G major pentatonic)", beside the song's
        /// scale.
        public var offer: String { "The Song's Pentatonic (\(step.scale.name))" }
    }

    /// The scale of `songName` in `confirmed`, played shifted by `shift`,
    /// off the path in a shape the person knows of the scales they
    /// `passed`; nil without a confirmed key, or in a mode the scale step
    /// doesn't drill.
    public init?(
        songName: String, confirmed: ModalScale?, shift: KeyShift, passed: Set<String>,
        path: [ScaleStep] = ScalePath.beginner
    ) {
        guard let played = confirmed?.shifted(by: shift), let type = played.mode.scaleType else {
            return nil
        }
        self.songName = songName
        step = ScalePath.step(
            practicing: Scale(key: played.home, type: type), passed: passed, path: path)
        pentatonic =
            played.mode.isYardstick
            ? nil
            : PentatonicOffer(
                step: ScalePath.step(
                    practicing: Scale(
                        key: played.home,
                        type: played.mode.isMajor ? .majorPentatonic : .minorPentatonic),
                    passed: passed, path: path))
    }

    /// "The Song's Scale (G Mixolydian)": what choosing it is called, beside
    /// the song's name, which a long title would cut short.
    public var offer: String { "The Song's Scale (\(step.scale.name))" }

    /// What the scale step says of the song while practicing `practiced`:
    /// that it is the song's scale, or the pentatonic that fits it, in any
    /// shape, or where to find the song's.
    public func line(practicing practiced: ScaleStep) -> String {
        if practiced.scale == step.scale { return "The scale of \(songName)'s key." }
        if practiced.scale == pentatonic?.step.scale {
            return "\(practiced.scale.name) fits \(songName), which is in \(step.scale.name)."
        }
        return "\(songName) is in \(step.scale.name): Choose Scale… offers it."
    }

    /// The modes advice where the song's own scale is a mode, and what to
    /// play meanwhile: its home's pentatonic, every note of which is in
    /// the mode. "…  Until then, G major pentatonic fits Harbor Road."
    /// Nil for a major or minor scale, or once `stillToDo` is.
    public func beforeModes(stillToDo: String?) -> String? {
        guard let stillToDo, let pentatonic else { return nil }
        return "\(stillToDo) Until then, \(pentatonic.step.scale.name) fits \(songName)."
    }
}
