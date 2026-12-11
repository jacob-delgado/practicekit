import Audio
import Foundation
import Theory

/// How a song was recorded: its guitar tuning, and the capo the band used.
/// Kept in `tuning.json` beside the song.
public struct SongTuning: Equatable, Sendable, Codable {
    /// The tuning.
    public var tuning: GuitarTuning
    /// The capo fret the song was played with; 0 for none.
    public var recordedCapo: Int

    /// A song in `tuning`, played with a capo at `recordedCapo`.
    public init(tuning: GuitarTuning = .standard, recordedCapo: Int = 0) {
        self.tuning = tuning
        self.recordedCapo = recordedCapo
    }

    /// What an old `transpose.txt` rule meant: +1 a half step down, +2 a
    /// whole step, +3 C♯ standard; -N played with a capo at fret N.
    public init(fromRule semitones: Int) {
        switch semitones {
        case 1: self.init(tuning: .halfStepDown)
        case 2: self.init(tuning: .wholeStepDown)
        case 3: self.init(tuning: .cSharpStandard)
        case let down where down < 0: self.init(recordedCapo: min(-down, 12))
        default: self.init()
        }
    }

    /// Whether a guitar with a capo at `capo` plays shapes of its own: the
    /// capo is on, and not at the band's fret, so the song stays in its key
    /// and its chords are named by the shapes behind the capo. A capo at
    /// the band's fret plays the band's shapes.
    public func playsOwnShapes(capo: Int) -> Bool { capo > 0 && capo != recordedCapo }

    /// The shift that lets a standard-tuned guitar, with no capo or the
    /// band's, play the band's shapes: up a half step for a song a half
    /// step down, down two for one played with capo 2 on a guitar without
    /// one. Nil for drop and open tunings, which only retuning matches,
    /// and with a capo of the person's own (``playsOwnShapes(capo:)``).
    public func standardShift(capo: Int = 0) -> KeyShift? {
        guard !playsOwnShapes(capo: capo), let offset = tuning.offsetFromStandard else {
            return nil
        }
        return KeyShift(semitones: -offset - recordedCapo + capo)
    }

    /// The shift that lets a guitar retuned to the song play the band's
    /// shapes: down by the band's capo on a guitar without one; none with
    /// the band's capo, or with one of the person's own.
    public func retunedShift(capo: Int = 0) -> KeyShift {
        playsOwnShapes(capo: capo) ? .none : KeyShift(semitones: capo - recordedCapo)
    }

    /// The tuning and capo a guitar needs to play along with the song moved
    /// by `shift`, as Key was saved: standard with no capo when the move is
    /// the one that lets standard play the band's shapes, the song's
    /// tuning with no capo when it's the one for a guitar retuned to it,
    /// and otherwise the song's tuning and the band's capo.
    public func guitar(playing shift: KeyShift) -> (tuning: GuitarTuning, capo: Int) {
        if standardShift() == shift { return (.standard, 0) }
        if retunedShift() == shift { return (tuning, 0) }
        return (tuning, recordedCapo)
    }

    /// What ``standardShift(capo:)`` makes up for, as a sentence: "The song
    /// is in E♭ standard (half step down) and the band's capo is at fret
    /// 2." A capo at the band's fret cancels it and goes unsaid. Nil when
    /// the song needs no shift, or a shift can't match it.
    public func standardShiftReason(capo: Int = 0) -> String? {
        guard let shift = standardShift(capo: capo), shift != .none else { return nil }
        var reasons: [String] = []
        if tuning != .standard { reasons.append("the song is in \(tuning.name)") }
        if recordedCapo != capo { reasons.append("the band's capo is at fret \(recordedCapo)") }
        let sentence = reasons.formatted(.list(type: .and))
        return sentence.prefix(1).uppercased() + sentence.dropFirst() + "."
    }

    /// The file the song's tuning is kept in, beside the song in
    /// `songFolder`.
    public static func url(in songFolder: URL) -> URL {
        songFolder.appending(path: "tuning.json")
    }

    /// The tuning saved beside the song, or nil when none was.
    public static func load(from songFolder: URL) throws(SongFile.Failure) -> SongTuning? {
        try SongFile.read(SongTuning.self, from: url(in: songFolder))
    }

    /// Saves the tuning beside the song, replacing the file atomically.
    public func save(to songFolder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: Self.url(in: songFolder), options: .atomic)
    }

    /// The song's tuning: as saved, or, the first time, from the library's
    /// old `transpose.txt` (then saved, so the file is read only once),
    /// or standard. Throws when the song's tuning or the library's rules
    /// can't be read, or the tuning found in them can't be saved.
    public static func resolve(
        songFolder: URL, relativePath: String, libraryFolder: URL
    ) throws -> SongTuning {
        if let saved = try load(from: songFolder) { return saved }
        let rules = try TransposeRules.load(from: libraryFolder.appending(path: "transpose.txt"))
        let semitones = rules.semitones(for: relativePath, default: Semitones(0)).value
        guard semitones != 0 else { return SongTuning() }
        let tuning = SongTuning(fromRule: Int(semitones.rounded()))
        try tuning.save(to: songFolder)
        return tuning
    }
}
