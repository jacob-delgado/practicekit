import Audio
import Foundation
import Library

/// What an export of one song or many came to: the mixes made, the songs
/// that couldn't be exported, and whether the person stopped it. One song's
/// failure doesn't stop the rest.
public struct ExportReport: Equatable, Sendable {
    /// The files made so far.
    public private(set) var filesMade = 0
    /// A sentence for each song that couldn't be exported, saying what to do.
    public private(set) var problems: [String] = []
    /// Whether the person stopped it before it reached the last song.
    public private(set) var wasStopped = false

    /// An export with nothing made yet.
    public init() {}

    /// Counts the files one song's export made.
    public mutating func add(filesMade count: Int) {
        filesMade += count
    }

    /// Notes a song that couldn't be exported, in a sentence saying what to
    /// do about it.
    public mutating func add(problem sentence: String) {
        problems.append(sentence)
    }

    /// Notes that the person stopped it.
    public mutating func stop() {
        wasStopped = true
    }

    /// What it came to, in a sentence: "Made 12 mixes.", "Every mix was
    /// already there.", or that it was stopped. Each file is a mix, as the
    /// sheet and its progress count them.
    public var summary: String {
        let mixes = ExportPlan.mixes(filesMade)
        if wasStopped {
            return filesMade == 0
                ? "Stopped before any mixes were made." : "Stopped after making \(mixes)."
        }
        if filesMade > 0 { return "Made \(mixes)." }
        return problems.isEmpty ? "Every mix was already there." : "No mixes were made."
    }
}

/// What an export of one song or many will make, counted before it
/// begins, to say how many mixes, what they are, and where they go.
public struct ExportPlan: Equatable, Sendable {
    /// The songs exported: the one chosen, or every song that can play.
    public enum Songs: Equatable, Sendable {
        case chosen(Song)
        /// Every song that can play, and how many can't, left out.
        case every([Song], cantPlay: Int = 0)

        /// Each song exported.
        public var all: [Song] {
            switch self {
            case .chosen(let song): [song]
            case .every(let songs, _): songs
            }
        }
    }

    /// The songs exported.
    public let songs: Songs
    /// The speeds below full that the slowed mixes are also made at.
    public let slowerSpeeds: [Double]
    /// The mixes it will make, each a file.
    public private(set) var filesToMake = 0
    /// The mixes already made, which it keeps.
    public private(set) var filesKept = 0
    /// The songs whose files couldn't be read to count them: their tuning
    /// or their mixes folder. Their export says what to do.
    public private(set) var songsUncounted = 0
    /// Each song counted whose mixes are made again for a guitar in
    /// standard tuning without a capo, and why.
    public private(set) var retunings: [Retuning] = []
    /// How many songs counted have their mixes made again for a guitar in
    /// standard tuning without a capo.
    public var songsRetuned: Int { retunings.count }

    /// Each song counted recorded off A = 440 Hz, whose mixes are put in
    /// tune with it, as it plays.
    public private(set) var offPitch: [OffPitch] = []

    /// Each song's mixes to make, by its identity; 0 for a song whose files
    /// couldn't be read to count them.
    public private(set) var mixesEach: [Song.ID: Int] = [:]

    /// A song recorded off A = 440 Hz, whose mixes are put in tune with it.
    public struct OffPitch: Equatable, Sendable {
        /// The song's name.
        public let song: String
        /// How far off it was recorded.
        public let pitch: RecordingPitch

        /// `song`, recorded at `pitch`; nil when that is in tune.
        public init?(_ song: String, recordedAt pitch: RecordingPitch) {
            guard !pitch.isInTune else { return nil }
            self.song = song
            self.pitch = pitch
        }
    }

    /// Why a song's mixes are made again for a guitar in standard tuning
    /// without a capo, and how far they move: a song recorded in another
    /// tuning, or played with a capo.
    public struct Retuning: Equatable, Sendable {
        /// How far its copies move, in frets: what their names' brackets say.
        public let semitones: Int
        /// Why, in a sentence naming the song: "In Harbor Road, the band's
        /// capo is at fret 2."
        public let reason: String

        /// The copies of `song`, recorded as `tuning` says; nil when a
        /// guitar in standard tuning without a capo plays it as recorded,
        /// or only retuning matches it.
        public init?(_ tuning: SongTuning, of song: String) {
            guard let shift = tuning.standardShift(),
                let reason = tuning.standardShiftReason(naming: song)
            else { return nil }
            semitones = shift.semitones
            self.reason = reason
        }

        /// What its copies' names' brackets mean: "“[-2 semitones]” means
        /// the mix was moved down 2 semitones (2 frets), …", a semitone a
        /// fret, as a guitarist counts.
        var bracketMeans: String {
            let bracket = Semitones(Double(semitones))
            let direction = semitones > 0 ? "up" : "down"
            let distance = abs(semitones)
            let moved =
                distance == 1
                ? "a semitone (one fret)" : "\(distance) semitones (\(distance) frets)"
            return "“[\(bracket)]” means the mix was moved \(direction) \(moved), "
                + ExportPlan.forAGuitarInStandardTuning
        }
    }

    init(songs: Songs, slowerSpeeds: [Double]) {
        self.songs = songs
        self.slowerSpeeds = slowerSpeeds
    }

    /// A plan counted elsewhere, as given: for a preview, which counts
    /// nothing on disk.
    public init(
        songs: Songs, slowerSpeeds: [Double], toMake: Int, kept: Int = 0,
        retuned: [Retuning] = [], offPitch: [OffPitch] = [], uncounted: Int = 0
    ) {
        self.init(songs: songs, slowerSpeeds: slowerSpeeds)
        filesToMake = toMake
        filesKept = kept
        retunings = retuned
        self.offPitch = offPitch
        songsUncounted = uncounted
    }

    /// Counts `song`, which will make `toMake` mixes and keep `kept`, made
    /// again as `retuning` says when it has one, and put in tune when it
    /// is `offPitch`.
    mutating func add(
        _ song: Song.ID, toMake: Int, kept: Int, retuning: Retuning?, offPitch: OffPitch?
    ) {
        mixesEach[song] = toMake
        filesToMake += toMake
        filesKept += kept
        if let retuning { retunings.append(retuning) }
        if let offPitch { self.offPitch.append(offPitch) }
    }

    /// Notes `song`, whose files couldn't be read to count them.
    mutating func addUncounted(_ song: Song.ID) {
        mixesEach[song] = 0
        songsUncounted += 1
    }

    /// Whether exporting would make nothing: every mix is made already, or
    /// there is no song. A song whose files couldn't be counted may still
    /// make some.
    public var makesNothing: Bool { filesToMake == 0 && songsUncounted == 0 }

    /// What it will make and where, in plain words: "Makes 12 mixes of
    /// Harbor Road: no guitar, guitar quiet…".
    public var sentence: String {
        guard !songs.all.isEmpty else { return noSongs }
        var sentences: [String] = []
        if filesToMake > 0 {
            sentences.append("Makes \(Self.mixes(filesToMake)) of \(what): \(made).")
            if songsRetuned > 0 { sentences.append(inStandardTuning) }
            if !offPitch.isEmpty { sentences.append(inTuneWithA440) }
            if filesKept > 0 { sentences.append("Keeps the \(filesKept) already made.") }
            sentences.append(place)
        } else if filesKept > 0 {
            sentences.append(
                "Every mix of \(what) is already made. To make them again, turn on “Replace "
                    + "mixes already made”.")
        }
        if songsUncounted > 0 {
            let songsFiles = songsUncounted == 1 ? "1 song's" : "\(songsUncounted) songs'"
            let their = songsUncounted == 1 ? "its" : "their"
            sentences.append(
                "\(songsFiles) files couldn't be read, so \(their) mixes aren't counted.")
        }
        return sentences.joined(separator: " ")
    }

    /// What the files' names say that isn't plain words, a sentence each:
    /// that "guitar" is the Guitar & Other track, "-12dB", "split - guitar
    /// L, band R", "@75%", and a bracket's semitones, for the first song
    /// that has them. None with no song to export.
    public var fileNames: [String] {
        guard !songs.all.isEmpty else { return [] }
        let speeds = slowerSpeeds.filter { $0 != 1 }.map(Self.percent).map {
            "“@\($0)” means at \($0) speed, in the same key"
        }
        let guitar =
            "“Guitar” in these names means the Guitar & Other track, so keys, horns, strings and "
            + "anything else that isn't drums, bass or vocals come and go with the guitar"
        var sentences = [guitar] + MixRecipe.all.compactMap(\.nameMeans) + speeds
        if let retuning = retunings.first { sentences.append(retuning.bracketMeans) }
        return sentences.map { "\($0)." }
    }

    /// Why there is nothing to export: no songs, or none that can play.
    private var noSongs: String {
        guard case .every(_, let cantPlay) = songs, cantPlay > 0 else {
            return "There are no songs to export yet. Import a song first."
        }
        return "No song can play yet, so there's nothing to export. Import a song, or import "
            + "one again whose separated tracks are missing."
    }

    /// The song chosen, or "your 3 songs", "that can play" when some can't.
    private var what: String {
        switch songs {
        case .chosen(let song): return song.name
        case .every(let songs, let cantPlay):
            let yours = songs.count == 1 ? "your song" : "your \(songs.count) songs"
            return cantPlay > 0 ? "\(yours) that can play" : yours
        }
    }

    /// Where the mixes go.
    private var place: String {
        switch songs {
        case .chosen: "They go in “mixes” in the song's folder in your library."
        case .every: "Each song's mixes go in “mixes” in its folder in your library."
        }
    }

    /// Each mix in plain words, the slowed first, and the speeds they are
    /// also made at: "no guitar, guitar quiet, …; the first four also at
    /// 75% speed".
    private var made: String {
        let slowed = MixRecipe.all.filter(\.isSlowed)
        let mixes = (slowed + MixRecipe.all.filter { !$0.isSlowed }).map(\.said)
        let list = mixes.formatted(.list(type: .and))
        let speeds = slowerSpeeds.filter { $0 != 1 }
        guard !speeds.isEmpty else { return list }
        let first = Self.spelledOut(slowed.count)
        let percents = speeds.map(Self.percent)
        return "\(list); the first \(first) also at \(percents.formatted(.list(type: .and))) speed"
    }

    /// What songs recorded in another tuning or with a capo add: their
    /// mixes again for a guitar in standard tuning without a capo, all but
    /// those of drums alone, and why, for one song.
    private var inStandardTuning: String {
        let made = "except \(Self.untransposed) is also made \(Self.forAGuitarInStandardTuning)"
        guard songsRetuned > 1 else {
            let every = if case .chosen = songs { "every mix" } else { "every mix of it" }
            return "\(retunings[0].reason.dropLast()), so \(every) \(made)."
        }
        return "For the \(songsRetuned) songs recorded in another tuning or with a capo, every "
            + "mix \(made)."
    }

    /// What songs recorded off A = 440 Hz add: that their mixes are put in
    /// tune, as the files aren't at the record's pitch, naming one song
    /// and how far off it was.
    private var inTuneWithA440: String {
        let tuned = "for a guitar tuned by a tuner"
        guard offPitch.count > 1 else {
            return "\(offPitch[0].song) was recorded \(offPitch[0].pitch.off), so its mixes are "
                + "put in tune with \(RecordingPitch.a440), \(tuned)."
        }
        return "The \(offPitch.count) songs recorded off \(RecordingPitch.a440) have their "
            + "mixes put in tune with it, \(tuned)."
    }

    /// Who a song's mixes made again are for.
    fileprivate static let forAGuitarInStandardTuning =
        "for a guitar in standard tuning without a capo"

    /// The mixes never made in another key: "drums only".
    private static let untransposed = MixRecipe.all.filter { !$0.isTransposed }.map(\.said)
        .formatted(.list(type: .and))

    /// "75%": a speed as a file's name gives it.
    private static func percent(_ speed: Double) -> String {
        "\(Int((speed * 100).rounded()))%"
    }

    /// "four": a count said in words, in the sheet's English whatever
    /// the Mac's language.
    private static func spelledOut(_ count: Int) -> String {
        let words = NumberFormatter()
        words.numberStyle = .spellOut
        words.locale = Locale(identifier: "en_US")
        return words.string(from: count as NSNumber) ?? "\(count)"
    }

    /// "1 mix", "12 mixes".
    static func mixes(_ count: Int) -> String {
        "\(count) \(count == 1 ? "mix" : "mixes")"
    }
}
