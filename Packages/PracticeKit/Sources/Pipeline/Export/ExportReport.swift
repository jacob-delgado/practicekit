import Audio
import Foundation
import Library
import PracticeVocabulary

/// What an export of one song or many came to: the mixes made, the songs
/// that couldn't be exported, and whether the person stopped it. One song's
/// failure doesn't stop the rest.
public struct ExportReport: Equatable, Sendable {
    /// The files made so far.
    public private(set) var filesMade = 0
    /// The mixes renamed and retagged for their song's tempo now.
    public private(set) var filesRenamed = 0
    /// A sentence for each song that couldn't be exported, saying what to do.
    public private(set) var problems: [String] = []
    /// A sentence for each song whose mixes were made without something it
    /// has, saying what to do about it: something to know, as its mixes
    /// are made.
    public private(set) var notes: [String] = []
    /// Whether the person stopped it before it reached the last song.
    public private(set) var wasStopped = false

    /// An export with nothing made yet.
    public init() {}

    /// Counts the files one song's export made.
    public mutating func add(filesMade count: Int) {
        filesMade += count
    }

    /// Counts the mixes one song's export renamed for its tempo now.
    public mutating func add(filesRenamed count: Int) {
        filesRenamed += count
    }

    /// Notes a song that couldn't be exported, in a sentence saying what to
    /// do about it.
    public mutating func add(problem sentence: String) {
        problems.append(sentence)
    }

    /// Why a song's mixes were made without its cover.
    public enum CoverLeftOut: Equatable, Sendable {
        /// The cover isn't a picture PracticeKit can read.
        case notAPicture
        /// Its file couldn't be read from the disk.
        case fileUnreadable
    }

    /// Notes that `song`'s mixes were made without its artwork, and
    /// `why`: for artwork that isn't a picture, how to choose some, from
    /// the song chosen in the sidebar, as the sheet's own song may not be
    /// the window's once it closes, and put it in the mixes made already;
    /// for artwork its disk wouldn't give, only that, as it may be a
    /// picture choosing again wouldn't change.
    public mutating func add(coverLeftOutOf song: String, because why: CoverLeftOut) {
        switch why {
        case .notAPicture:
            notes.append(
                "\(song)'s mixes have no artwork, as its saved artwork isn't a picture "
                    + "PracticeKit can read. To give it artwork, choose \(song) in the sidebar, "
                    + "then Song › Choose Artwork…, and export again with “Replace mixes already "
                    + "made” on.")
        case .fileUnreadable:
            notes.append(
                "\(song)'s mixes have no artwork, as its artwork couldn't be read from your "
                    + "library's disk.")
        }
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
        // Only their names and tags gave the old tempo: their sound is as
        // it was.
        let renamed = "for the song's tempo now"
        if filesMade > 0 {
            return filesRenamed > 0
                ? "Made \(mixes), and renamed \(filesRenamed) \(renamed)." : "Made \(mixes)."
        }
        if filesRenamed > 0 { return "Renamed \(ExportPlan.mixes(filesRenamed)) \(renamed)." }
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
    /// The mixes kept that were made for a tempo their song no longer
    /// has, which it renames and retags rather than make again.
    public private(set) var filesRenamed = 0
    /// The songs whose mixes folder couldn't be read to count them.
    /// Their export says what to do.
    public private(set) var songsUncounted = 0
    /// Each song counted with mixes to make that are made again for a
    /// guitar in standard tuning without a capo, and why.
    public private(set) var retunings: [Retuning] = []
    /// How many songs counted have their mixes made again for a guitar in
    /// standard tuning without a capo.
    public var songsRetuned: Int { retunings.count }

    /// Each song counted with mixes to make recorded off A = 440 Hz,
    /// whose mixes are put in tune with it for other players, whatever
    /// this Mac's tuner is set to.
    public private(set) var offPitch: [OffPitch] = []

    /// The songs counted keeping mixes made by an export before this
    /// version, which may be at their recording's pitch.
    private var keptAtRecordingPitch: [String] = []

    /// The songs counted keeping mixes made before their artwork
    /// changed, which carry the artwork they were made with.
    private var keptBeforeArtwork: [String] = []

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

        /// Whether mixes an export made before this version are at its
        /// recording's pitch: those put in tune only a recording 10 cents
        /// or more off A = 440 Hz.
        var wasLeftByEarlierExports: Bool { abs(pitch.offset.value) < 0.1 }
    }

    /// Why a song's mixes are made again for a guitar in standard tuning
    /// without a capo, and how far they move: a song recorded in another
    /// tuning, or played with a capo.
    public struct Retuning: Equatable, Sendable {
        /// The song's name.
        public let song: String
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
            self.song = song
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
        songs: Songs, slowerSpeeds: [Double], toMake: Int, kept: Int = 0, renamed: Int = 0,
        retuned: [Retuning] = [], offPitch: [OffPitch] = [], uncounted: Int = 0
    ) {
        self.init(songs: songs, slowerSpeeds: slowerSpeeds)
        filesToMake = toMake
        filesKept = kept
        filesRenamed = renamed
        retunings = retuned
        self.offPitch = offPitch
        songsUncounted = uncounted
    }

    /// Counts `song`, which will make `toMake` mixes and keep `kept`, made
    /// again as `retuning` says when it has one, and put in tune when it
    /// is `offPitch`. Only a song with mixes to make is said to be
    /// retuned; one keeping mixes made before this version, when they
    /// may be at its recording's pitch, is said to.
    mutating func add(
        _ song: Song.ID, toMake: Int, kept: Int, retuning: Retuning?, offPitch: OffPitch?
    ) {
        mixesEach[song] = toMake
        filesToMake += toMake
        filesKept += kept
        if toMake > 0, let retuning { retunings.append(retuning) }
        if toMake > 0, let offPitch { self.offPitch.append(offPitch) }
        if kept > 0, let offPitch, offPitch.wasLeftByEarlierExports {
            keptAtRecordingPitch.append(offPitch.song)
        }
    }

    /// Notes `song`, keeping mixes made before its artwork changed.
    mutating func add(keptBeforeArtwork song: String) {
        keptBeforeArtwork.append(song)
    }

    /// Counts `count` mixes kept that it renames for their song's tempo
    /// now.
    mutating func add(renamed count: Int) {
        filesRenamed += count
    }

    /// Notes `song`, whose files couldn't be read to count them.
    mutating func addUncounted(_ song: Song.ID) {
        mixesEach[song] = 0
        songsUncounted += 1
    }

    /// Whether exporting would do nothing: every mix is made already, none
    /// to rename, or there is no song. A song whose files couldn't be
    /// counted may still make some.
    public var makesNothing: Bool { filesToMake == 0 && filesRenamed == 0 && songsUncounted == 0 }

    /// Where the mixes are once every one is made, for the sheet to offer
    /// them in Export's place: one song's mixes folder, to show in Finder;
    /// many songs', each in its own song's folder, which Finder can't show
    /// together, to copy into one (``MixesCopy``). Nil while any is still
    /// to make or rename, or uncounted: then Export is offered.
    public var madeMixes: ExportRun.Mixes? {
        guard everyMixIsMade else { return nil }
        let all = songs.all
        guard all.count == 1, let song = all.first else { return .ofSongs(.notCopied) }
        return .inFolder(SongFolder.mixes(in: song.folder))
    }

    /// Whether every mix is made already, kept, none to rename, and none
    /// left uncounted: the mixes are there to show.
    public var everyMixIsMade: Bool {
        filesToMake == 0 && filesRenamed == 0 && filesKept > 0 && songsUncounted == 0
    }

    /// What the mixes made differ by from the recording, each its own
    /// short line naming its songs, said apart from ``sentence`` so none
    /// is missed: copies for a guitar in standard tuning without a capo,
    /// mixes put in tune with A = 440 Hz, the A they stay at when this
    /// Mac's tuner, at `hertz`, is set to another, mixes kept from an
    /// earlier export that may be at the recording's pitch, and mixes
    /// kept from before their song's artwork changed.
    public func notices(tunerAt hertz: Int) -> [String] {
        var notices: [String] = []
        if !retunings.isEmpty { notices.append(inStandardTuning) }
        if !offPitch.isEmpty { notices.append(inTuneWithA440) }
        if filesToMake > 0, hertz != 440 {
            notices.append(
                "Your tuner is set to A\u{00A0}=\u{00A0}\(hertz)\u{00A0}Hz; mixes for other "
                    + "players stay at 440.")
        }
        if !keptAtRecordingPitch.isEmpty { notices.append(atRecordingPitch) }
        if !keptBeforeArtwork.isEmpty { notices.append(beforeArtwork) }
        return notices
    }

    /// What it will make and where, in plain words: "Makes 12 mixes of
    /// Harbor Road: no guitar, guitar quiet…".
    public var sentence: String {
        guard !songs.all.isEmpty else { return noSongs }
        var sentences: [String] = []
        if filesToMake > 0 {
            sentences.append("Makes \(Self.mixes(filesToMake)) of \(what): \(made).")
            if filesKept > 0 { sentences.append("Keeps the \(filesKept) already made.") }
            if let renaming { sentences.append(renaming) }
            sentences.append(place)
        } else if filesKept > 0 {
            sentences.append(
                "Every mix of \(what) is already made, \(placeMade). To make them again, turn on "
                    + "“Replace mixes already made”.")
            if let renaming { sentences.append(renaming) }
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

    /// The mixes it renames for their song's tempo now, said apart from
    /// those it makes, and that only their names change; nil with none.
    private var renaming: String? {
        guard filesRenamed > 0 else { return nil }
        let one = filesRenamed == 1
        return "Renames \(Self.mixes(filesRenamed)) whose \(one ? "name gives" : "names give") "
            + "the song's old tempo. \(one ? "Its" : "Their") sound doesn't change."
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

    /// Where the mixes made already are.
    private var placeMade: String {
        switch songs {
        case .chosen: "in “mixes” in the song's folder in your library"
        case .every: "each song's in “mixes” in its folder in your library"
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
        let first = slowed.count.spelledOut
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
        return "\(Self.named(retunings.map(\.song))) were recorded in another tuning or with a "
            + "capo, so every mix of them \(made)."
    }

    /// What songs recorded off A = 440 Hz add: that their mixes are put in
    /// tune with it, as the files aren't at the record's pitch, naming the
    /// songs, and how far off one was.
    private var inTuneWithA440: String {
        let tuned = "to match a guitar tuned with a tuner"
        guard offPitch.count > 1 else {
            return "\(offPitch[0].song) was recorded \(offPitch[0].pitch.off). Its mixes are put "
                + "in tune with \(RecordingPitch.a440), \(tuned)."
        }
        return "\(Self.named(offPitch.map(\.song))) were recorded a little off "
            + "\(RecordingPitch.a440). Their mixes are put in tune with it, \(tuned)."
    }

    /// What songs keeping mixes an earlier export made add: that those
    /// may be at the recording's pitch, and how to make them in tune.
    private var atRecordingPitch: String {
        let remake = "Turn on “Replace mixes already made” to make them in tune."
        guard keptAtRecordingPitch.count > 1 else {
            return "\(keptAtRecordingPitch[0])'s mixes already made may be at the recording's "
                + "pitch. \(remake)"
        }
        return "The mixes already made of \(Self.named(keptAtRecordingPitch)) may be at their "
            + "recordings' pitch. \(remake)"
    }

    /// What songs keeping mixes made before their artwork changed add:
    /// that those carry the artwork they were made with, and how to put
    /// the new one on them.
    private var beforeArtwork: String {
        let replace = "Turn on “Replace mixes already made” to put it on them."
        guard keptBeforeArtwork.count > 1 else {
            return "\(keptBeforeArtwork[0])'s artwork changed after its mixes were made. "
                + replace
        }
        return "The artwork of \(Self.named(keptBeforeArtwork)) changed after their mixes were "
            + "made. \(replace)"
    }

    /// Up to three songs by name, then how many more: "Harbor Road, Night
    /// Drive, Low Tide, and 4 more".
    static func named(_ songs: [String]) -> String {
        let shown = songs.count > 3 ? Array(songs.prefix(3)) + ["\(songs.count - 3) more"] : songs
        return shown.formatted(.list(type: .and))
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

    /// "1 mix", "12 mixes".
    static func mixes(_ count: Int) -> String {
        "\(count) \(count == 1 ? "mix" : "mixes")"
    }
}
