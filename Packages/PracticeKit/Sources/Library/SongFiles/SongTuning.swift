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

    /// The shift that lets a standard-tuned guitar with a capo at `capo`
    /// play the song's own shapes: up a half step for a song a half step
    /// down, down two for one played with capo 2. Nil for drop and open
    /// tunings, which only retuning matches.
    public func standardShift(capo: Int = 0) -> KeyShift? {
        tuning.offsetFromStandard.map { KeyShift(semitones: -$0 - recordedCapo + capo) }
    }

    /// What ``standardShift(capo:)`` makes up for, as a sentence: "The song
    /// is in E♭ standard (half step down) and your capo is at fret 2." Two
    /// capos at the same fret cancel and go unsaid. Nil when the song needs
    /// no shift, or only retuning matches it.
    public func standardShiftReason(capo: Int = 0) -> String? {
        guard let shift = standardShift(capo: capo), shift != .none else { return nil }
        var reasons: [String] = []
        if tuning != .standard { reasons.append("the song is in \(tuning.name)") }
        if recordedCapo != capo {
            if recordedCapo != 0 { reasons.append("the band's capo is at fret \(recordedCapo)") }
            if capo != 0 { reasons.append("your capo is at fret \(capo)") }
        }
        let sentence = reasons.formatted(.list(type: .and))
        return sentence.prefix(1).uppercased() + sentence.dropFirst() + "."
    }

    static func url(in songFolder: URL) -> URL {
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
