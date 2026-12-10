import Foundation
import Theory

/// A song's chords as the person entered them, in the order they come,
/// and the way they chose to play each one. Kept in `chords.json` beside
/// the song, so the choice is the song's, not one session's.
public struct SongChords: Equatable, Sendable, Codable {
    /// The chords in the order they are played, repeats included: the
    /// changes between neighbors are what the drill practices.
    public private(set) var progression: [Chord] = []
    /// The chosen way to play each chord: a ``Voicing/id`` by chord symbol.
    public private(set) var chosen: [String: String] = [:]

    /// No chords yet.
    public init() {}

    /// Each chord once, in the order it first comes.
    public var chords: [Chord] {
        var seen = Set<Chord>()
        return progression.filter { seen.insert($0).inserted }
    }

    /// Adds `chord` to the end of the progression.
    public mutating func append(_ chord: Chord) {
        progression.append(chord)
    }

    /// Removes the chord at `index`; a chord no longer in the song forgets
    /// its chosen shape.
    public mutating func remove(at index: Int) {
        guard progression.indices.contains(index) else { return }
        let chord = progression.remove(at: index)
        if !progression.contains(chord) { chosen[chord.symbol] = nil }
    }

    /// Replaces the progression; chords still in it keep their shapes.
    public mutating func setProgression(_ chords: [Chord]) {
        progression = chords
        let symbols = Set(chords.map(\.symbol))
        chosen = chosen.filter { symbols.contains($0.key) }
    }

    /// Plays `chord` with the way named `voicingID`. A shape behind a capo
    /// moves every chord behind it, since a capo stays put for the whole
    /// song; a capo some chord has no shape for isn't chosen.
    public mutating func choose(_ voicingID: String, for chord: Chord) {
        guard let way = ChordShapes.ways(toPlay: chord).first(where: { $0.id == voicingID }),
            capos.contains(way.capo)
        else { return }
        if way.capo != capo() { useCapo(way.capo) }
        chosen[chord.symbol] = voicingID
    }

    /// The chords moved by `shift`, as a song with its Key shifted is
    /// played: each chord's chosen shape goes with it, and a capo moves
    /// with them, or comes off while no fret has it.
    public func transposed(by shift: KeyShift) -> SongChords {
        var moved = SongChords()
        moved.progression = progression.map { $0.transposed(by: shift) }
        moved.chosen = Dictionary(
            chosen.compactMap { symbol, voicingID in
                guard let chord = Chord(symbol: symbol) else { return nil }
                let movedChord = chord.transposed(by: shift)
                return (
                    movedChord.symbol,
                    Self.way(voicingID, of: chord, movedTo: movedChord, by: shift)
                )
            },
            uniquingKeysWith: { first, _ in first })
        return moved
    }

    /// The way `voicingID` of `chord` is called on `moved`, `shift` away:
    /// the same, but behind a capo `shift` frets along, round the octave.
    /// Where no capo goes, the chosen way is kept as it was: it is none
    /// of the moved chord's, so the chord shows its easiest way, and
    /// moving back, as saving does, finds it again.
    private static func way(
        _ voicingID: String, of chord: Chord, movedTo moved: Chord, by shift: KeyShift
    ) -> String {
        guard
            let way = ChordShapes.ways(toPlay: chord).first(where: { $0.id == voicingID }),
            case .capo(let fret, let shape) = way.kind
        else { return voicingID }
        let kind = Voicing.Kind.capo(((fret + shift.semitones) % 12 + 12) % 12, shape: shape)
        return ChordShapes.ways(toPlay: moved).first { $0.kind == kind }?.id ?? voicingID
    }

    /// The way chosen for `chord`, or its easiest way behind the capo if
    /// none was chosen.
    public func voicing(for chord: Chord, yourCapo: Int = 0) -> Voicing? {
        let ways = ways(toPlay: chord, yourCapo: yourCapo)
        return ways.first { $0.id == chosen[chord.symbol] } ?? ways.first
    }

    /// The fret of the capo every chord is played behind; 0 for none. It
    /// is the capo of the first chord with a shape chosen, so a chord added
    /// in front doesn't take it off, or with none chosen `yourCapo`, the
    /// capo on the person's guitar this visit, when every chord has a shape
    /// there.
    public func capo(yourCapo: Int = 0) -> Int {
        let chosenWay = chords.lazy.compactMap { chord in
            ChordShapes.ways(toPlay: chord).first { $0.id == chosen[chord.symbol] }
        }.first
        let fret = chosenWay?.capo ?? yourCapo
        return capos.contains(fret) ? fret : 0
    }

    /// How the capo on the person's guitar, `yourCapo`, differs from the
    /// one the chords are shown behind; nil when they agree, with no capo
    /// on, or with no chords yet to show.
    public func mismatch(yourCapo: Int) -> CapoMismatch? {
        guard yourCapo > 0, !chords.isEmpty else { return nil }
        if let shapeless = chords.first(where: { chord in
            !ChordShapes.ways(toPlay: chord).contains { $0.capo == yourCapo }
        }) {
            return .noShape(shapeless)
        }
        let shown = capo(yourCapo: yourCapo)
        return shown == yourCapo ? nil : .shapesChosen(capo: shown)
    }

    /// Each chord's open shape behind the song's capo, with the chord it
    /// sounds as: the E shape sounding as G with a capo at fret 3. Empty
    /// with no capo.
    public func shapesBehindTheCapo(yourCapo: Int = 0) -> [(shape: Chord, sounds: Chord)] {
        chords.compactMap { chord in
            guard case .capo(_, let shape) = voicing(for: chord, yourCapo: yourCapo)?.kind else {
                return nil
            }
            return (shape, chord)
        }
    }

    /// No capo, then each fret where every chord has a shape behind a capo.
    public var capos: [Int] {
        let frets = chords.map { chord in
            Set(ChordShapes.ways(toPlay: chord).map(\.capo).filter { $0 > 0 })
        }
        let shared = frets.dropFirst().reduce(frets.first ?? []) { $0.intersection($1) }
        return [0] + shared.sorted()
    }

    /// Plays every chord behind a capo on `fret`, or none for 0, each in its
    /// easiest shape there.
    public mutating func useCapo(_ fret: Int) {
        for chord in chords { chosen[chord.symbol] = ways(toPlay: chord, capo: fret).first?.id }
    }

    /// The ways to play `chord` behind the song's one capo.
    public func ways(toPlay chord: Chord, yourCapo: Int = 0) -> [Voicing] {
        ways(toPlay: chord, capo: capo(yourCapo: yourCapo))
    }

    /// `chord`'s ways behind a capo on `fret`; all of them if it has none
    /// there, so a chord is never left without a way to play it.
    private func ways(toPlay chord: Chord, capo fret: Int) -> [Voicing] {
        let all = ChordShapes.ways(toPlay: chord)
        let behind = all.filter { $0.capo == fret }
        return behind.isEmpty ? all : behind
    }

    /// How the capo on the person's guitar differs from the chords' own.
    public enum CapoMismatch: Equatable, Sendable {
        /// `chord` has no shape behind the guitar's capo, so the chords
        /// are shown without one.
        case noShape(Chord)
        /// The shapes chosen for the song are behind a capo at `capo`, or
        /// none for 0.
        case shapesChosen(capo: Int)
    }

    /// The file the song's chords are kept in, beside the song in
    /// `songFolder`.
    public static func url(in songFolder: URL) -> URL {
        songFolder.appending(path: "chords.json")
    }

    /// The chords saved beside the song, or none.
    public static func load(from songFolder: URL) throws(SongFile.Failure) -> SongChords {
        guard var chords = try SongFile.read(SongChords.self, from: url(in: songFolder)) else {
            return SongChords()
        }
        // Shapes chosen under an older spelling ("A♭m") belong to the chord
        // as it is spelled now ("G♯m").
        chords.chosen = Dictionary(
            chords.chosen.map { (Chord(symbol: $0.key)?.symbol ?? $0.key, $0.value) },
            uniquingKeysWith: { first, _ in first })
        return chords
    }

    /// Saves the chords beside the song, replacing the file atomically.
    public func save(to songFolder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: Self.url(in: songFolder), options: .atomic)
    }
}
