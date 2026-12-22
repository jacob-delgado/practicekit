/// A guitar as set up to play a song: its tuning and its capo.
public struct GuitarSetup: Equatable, Sendable {
    /// The strings' tuning.
    public var tuning: GuitarTuning
    /// The capo's fret; 0 for none.
    public var capo: Int

    /// The frets a capo goes on: none, or up to the 12th. Tuning and
    /// Capo offers them for the band's capo and the person's, and the
    /// journal keeps the band's within them; advice keeps to fewer
    /// (``Capo/advisedFrets``).
    public static let capoFrets = 0...12

    /// A guitar in `tuning` with a capo at `capo`, none by default.
    public init(tuning: GuitarTuning = .standard, capo: Int = 0) {
        self.tuning = tuning
        self.capo = capo
    }

    /// The tuning, and the capo if there is one: "Drop D, capo 1".
    public var described: String {
        capo > 0 ? "\(tuning.name), capo \(capo)" : tuning.name
    }

    /// What to change from `previous` to play this way, as a setlist says
    /// it between songs: "Retune to Drop D, capo on 1", "Capo on 2",
    /// "Move the capo to 3", "Capo off"; nil when nothing changes.
    public func change(from previous: GuitarSetup) -> String? {
        let capoChange: String? =
            switch (previous.capo, capo) {
            case (let before, let after) where before == after: nil
            case (_, 0): "capo off"
            case (0, let after): "capo on \(after)"
            case (_, let after): "move the capo to \(after)"
            }
        guard tuning != previous.tuning else {
            return capoChange.map { $0.prefix(1).uppercased() + $0.dropFirst() }
        }
        return ["Retune to \(tuning.name)", capoChange].compactMap(\.self).joined(separator: ", ")
    }
}
