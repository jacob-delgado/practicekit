import Audio
import Foundation
import Library
import PracticeVocabulary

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
    /// has, or before it had one, which it renames and retags rather than
    /// make again.
    public private(set) var filesRenamed = 0
    /// Of ``filesRenamed``, those named without a tempo, made before
    /// their song had one.
    private var filesRenamedUntimed = 0
    /// Of ``filesRenamed``, those an earlier version named with their
    /// song's tempo now, rounded another way.
    private var filesRenamedByRounding = 0
    /// The slowest speed below full of the mixes renamed; nil with none
    /// slowed among them.
    private var slowestRenamed: Double?
    /// The songs counted with mixes to rename for their tempo now.
    private var songsRenamed: [Song] = []
    /// The songs counted with mixes to make or rename, whose names give
    /// their tempo.
    private var songsNamed: [Song] = []
    /// The mixes kept that were made before their song's artwork
    /// changed, which it gives the artwork rather than make again.
    public private(set) var filesGivenArtwork = 0
    /// Each song whose artwork changed since some of its mixes were made
    /// but can't go on them, as it isn't a picture, or couldn't be read.
    private var artworkLeftOff: [ArtworkLeftOff] = []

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

    /// Each song's mixes to make, by its identity; 0 for a song whose files
    /// couldn't be read to count them.
    public private(set) var mixesEach: [Song.ID: Int] = [:]

    init(songs: Songs, slowerSpeeds: [Double]) {
        self.songs = songs
        self.slowerSpeeds = slowerSpeeds
    }

    /// A plan counted elsewhere, as given: for a preview, which counts
    /// nothing on disk. Of the `renamed` mixes, every song's,
    /// `renamedUntimed` were named before their song had a tempo, and
    /// `renamedByRounding` with its tempo rounded another way; the
    /// slowest speed among them, below full, is `slowestRenamed`.
    public init(
        songs: Songs, slowerSpeeds: [Double], toMake: Int, kept: Int = 0, renamed: Int = 0,
        renamedUntimed: Int = 0, renamedByRounding: Int = 0, slowestRenamed: Double? = nil,
        givenArtwork: Int = 0, retuned: [Retuning] = [], offPitch: [OffPitch] = [],
        uncounted: Int = 0
    ) {
        self.init(songs: songs, slowerSpeeds: slowerSpeeds)
        filesToMake = toMake
        filesKept = kept
        filesRenamed = renamed
        filesRenamedUntimed = renamedUntimed
        filesRenamedByRounding = renamedByRounding
        self.slowestRenamed = slowestRenamed
        songsRenamed = renamed > 0 ? songs.all : []
        songsNamed = toMake > 0 || renamed > 0 ? songs.all : []
        filesGivenArtwork = givenArtwork
        retunings = retuned
        self.offPitch = offPitch
        songsUncounted = uncounted
    }

    /// Whether exporting would do nothing: every mix is made already, none
    /// to rename or give new artwork, or there is no song. A song whose
    /// files couldn't be counted may still make some.
    public var makesNothing: Bool {
        filesToMake == 0 && filesRenamed == 0 && filesGivenArtwork == 0 && songsUncounted == 0
    }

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

    /// Whether every mix is made already, kept, none to rename or give
    /// new artwork, and none left uncounted: the mixes are there to show.
    public var everyMixIsMade: Bool {
        filesToMake == 0 && filesRenamed == 0 && filesGivenArtwork == 0 && filesKept > 0
            && songsUncounted == 0
    }

    /// What the mixes made differ by from the recording, each its own
    /// short line naming its songs, said apart from ``sentence`` so none
    /// is missed: copies for a guitar in standard tuning without a capo,
    /// mixes put in tune with A = 440 Hz, the A they stay at when this
    /// Mac's tuner, at `hertz`, is set to another, and mixes kept from an
    /// earlier export that may be at the recording's pitch; last, an
    /// estimated tempo the names give, and how to check it, `check`.
    public func notices(
        tunerAt hertz: Int, checkingTempo check: TempoCheck = .songMenu
    )
        -> [String]
    {
        var notices: [String] = []
        if !retunings.isEmpty { notices.append(inStandardTuning) }
        if !offPitch.isEmpty { notices.append(inTuneWithA440) }
        if filesToMake > 0, hertz != 440 {
            notices.append(
                "Your tuner is set to A\u{00A0}=\u{00A0}\(hertz)\u{00A0}Hz; mixes for other "
                    + "players stay at 440.")
        }
        if !keptAtRecordingPitch.isEmpty { notices.append(atRecordingPitch) }
        if let estimated = estimated(checking: check) { notices.append(estimated) }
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
            if let givingArtwork { sentences.append(givingArtwork) }
            sentences.append(place)
        } else if filesKept > 0 {
            // What Export does to some comes before how to make them all
            // again, never read as what Replace does.
            sentences.append("Every mix of \(what) is already made, \(placeMade).")
            let doing = [renaming, givingArtwork].compactMap(\.self)
            sentences += doing
            sentences.append(
                "To make \(doing.isEmpty ? "them" : "every mix") again, turn on “Replace mixes "
                    + "already made”.")
        }
        sentences += artworkLeftOff.map(\.sentence)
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
        var sentences = [guitar] + MixRecipe.all.compactMap(\.nameMeans) + speeds + tempoMeans
        if let retuning = retunings.first { sentences.append(retuning.bracketMeans) }
        return sentences.map { "\($0)." }
    }

    /// What a tempo in the names means, for the first song with one: the
    /// mix's own, at its speed, a slowed mix's worked out; and that one
    /// not confirmed is an estimate. None with no tempo.
    private var tempoMeans: [String] {
        guard let tempo = songs.all.lazy.map(\.tempo).first(where: { $0.fullSpeedBPM != nil }),
            let full = tempo.fullSpeedBPM
        else { return [] }
        var means = ["“\(full) BPM” is the song's tempo"]
        if let speed = slowerSpeeds.first(where: { $0 < 1 }), let slowed = tempo.bpm(atSpeed: speed)
        {
            means = [
                "“\(slowed) BPM” is the mix's own tempo, at its speed: the \(Self.percent(speed)) "
                    + "mixes of a \(full) BPM song say \(slowed) BPM"
            ]
        }
        if songs.all.contains(where: { $0.tempo.fullSpeedBPM != nil && !$0.tempo.isConfirmed }) {
            means.append(
                "The BPM in a name is an estimate until you confirm the song's tempo in Song › "
                    + "Song Tempo… (⌥⌘B)")
        }
        return means
    }

    /// The mixes it gives their song's new artwork, said apart from those
    /// it makes, and that their sound stays; nil with none.
    private var givingArtwork: String? {
        guard filesGivenArtwork > 0 else { return nil }
        let one = filesGivenArtwork == 1
        return "Puts the new artwork on \(Self.mixes(filesGivenArtwork)) made before "
            + "\(one ? "its" : "their") song's artwork changed. \(one ? "Its" : "Their") sound "
            + "doesn't change."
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
    fileprivate static func percent(_ speed: Double) -> String {
        "\(Int((speed * 100).rounded()))%"
    }

    /// "1 mix", "12 mixes".
    static func mixes(_ count: Int) -> String {
        "\(count) \(count == 1 ? "mix" : "mixes")"
    }
}

/// How a plan is counted, song by song.
extension ExportPlan {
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
        if toMake > 0, let named = songs.all.first(where: { $0.id == song }) {
            songsNamed.append(named)
        }
        filesKept += kept
        if toMake > 0, let retuning { retunings.append(retuning) }
        if toMake > 0, let offPitch { self.offPitch.append(offPitch) }
        if kept > 0, let offPitch, offPitch.wasLeftByEarlierExports {
            keptAtRecordingPitch.append(offPitch.song)
        }
    }

    /// Counts `count` mixes of `song` kept that were made before its
    /// artwork changed: those it gives the artwork, where it can go in a
    /// mix; else said apart, never promised.
    mutating func addArtwork(of song: Song, toMixes count: Int) {
        guard count > 0 else { return }
        switch MixTags(song).cover {
        case .picture: filesGivenArtwork += count
        case .leftOut(let why):
            artworkLeftOff.append(ArtworkLeftOff(song: song.name, mixes: count, why: why))
        case .none: break
        }
    }

    /// Counts the mixes of `song` kept that it renames for its tempo now,
    /// at `speeds`: `untimed` of them named without one, as made before
    /// it had a tempo, and `byRounding` named by an earlier version with
    /// its tempo now, rounded another way.
    mutating func add(renamed speeds: [Double], untimed: Int, byRounding: Int, of song: Song) {
        guard !speeds.isEmpty else { return }
        filesRenamed += speeds.count
        filesRenamedUntimed += untimed
        filesRenamedByRounding += byRounding
        if let slowest = speeds.filter({ $0 < 1 }).min() {
            slowestRenamed = min(slowestRenamed ?? slowest, slowest)
        }
        songsRenamed.append(song)
        if !songsNamed.contains(where: { $0.id == song.id }) { songsNamed.append(song) }
    }

    /// Notes `song`, whose files couldn't be read to count them.
    mutating func addUncounted(_ song: Song.ID) {
        mixesEach[song] = 0
        songsUncounted += 1
    }
}

/// What a plan says of the tempos in the names: the mixes it renames for
/// their song's tempo now, and the tempos the names give that are
/// estimated.
extension ExportPlan {
    /// How the sheet offers to check an estimated tempo before its names
    /// go to other players.
    public enum TempoCheck: Sendable {
        /// Its own Check Tempo… button, for the song chosen.
        case checkTempoButton
        /// Cancel, then the Song menu's Song Tempo….
        case songMenu
    }

    /// The songs whose mixes made or renamed will give a tempo found and
    /// not confirmed, an estimate.
    public var estimatedSongs: [Song] {
        songsNamed.filter { $0.tempo.fullSpeedBPM != nil && !$0.tempo.isConfirmed }
    }

    /// The mixes it renames for their song's tempo now, said apart from
    /// those it makes: what they were named, with an old tempo, without
    /// one, or by an earlier version's rounding, the tempo they show, and
    /// that only their names change. Nil with none.
    fileprivate var renaming: String? {
        guard filesRenamed > 0 else { return nil }
        let untimed = filesRenamedUntimed
        let byRounding = filesRenamedByRounding
        let old = filesRenamed - untimed - byRounding
        let kinds = [
            (old, "named with an old tempo"),
            (untimed, "named without \(old > 0 ? "one" : "a tempo")"),
            (byRounding, "an earlier version named with their tempo rounded another way"),
        ]
        .filter { $0.0 > 0 }
        let renames =
            if kinds.count == 1 {
                "Renames \(Self.mixes(filesRenamed)) \(kinds[0].1) to show \(tempoShown)."
            } else {
                "Renames \(Self.mixes(filesRenamed)) to show \(tempoShown): "
                    + kinds.map { "\($0.0) \($0.1)" }.formatted(.list(type: .and)) + "."
            }
        return "\(renames) \(filesRenamed == 1 ? "Its" : "Their") sound doesn't change."
    }

    /// The tempo the mixes renamed show: "the song's tempo, 76 BPM", with
    /// a slowed mix's among them "(57 at 75% speed)", "the song's
    /// estimated tempo, about 92 BPM", or, for many songs, "their song's
    /// tempo".
    private var tempoShown: String {
        guard case .chosen(let song) = songs, let bpm = song.tempo.fullSpeedBPM else {
            return "their song's tempo"
        }
        let about = song.tempo.isConfirmed ? "" : "about "
        let slowed = slowestRenamed.flatMap { speed in
            song.tempo.bpm(atSpeed: speed).map {
                " (\(about)\($0) at \(Self.percent(speed)) speed)"
            }
        }
        return song.tempo.isConfirmed
            ? "the song's tempo, \(bpm) BPM\(slowed ?? "")"
            : "the song's estimated tempo, about \(bpm) BPM\(slowed ?? "")"
    }

    /// That the tempo the names give is estimated, and how to check it
    /// first, `check`; nil with none estimated.
    private func estimated(checking check: TempoCheck) -> String? {
        let estimated = estimatedSongs
        let menu = "Song › Song Tempo… (⌥⌘B)"
        guard let first = estimated.first else { return nil }
        guard estimated.count == 1, let bpm = first.tempo.fullSpeedBPM else {
            return "\(Self.named(estimated.map(\.name))) have estimated tempos, which their "
                + "mixes' names give: to check them first, choose Cancel, choose each in the "
                + "sidebar, then \(menu)."
        }
        let said =
            "\(first.name)'s tempo, about \(bpm) BPM, is estimated, and its mixes' names "
            + "give it:"
        switch (songs, check) {
        case (.chosen, .checkTempoButton): return "\(said) choose Check Tempo… to check it first."
        case (.chosen, .songMenu): return "\(said) to check it first, choose Cancel, then \(menu)."
        case (.every, _):
            return "\(said) to check it first, choose Cancel, choose \(first.name) in the "
                + "sidebar, then \(menu)."
        }
    }
}

/// What a plan says of a song apart: why its mixes are made again, put
/// in tune, or can't take its new artwork.
extension ExportPlan {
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

    /// A song's new artwork that can't go on its mixes made before it.
    private struct ArtworkLeftOff: Equatable, Sendable {
        /// The song's name.
        let song: String
        /// Its mixes made before its artwork changed.
        let mixes: Int
        /// Why it can't go on them.
        let why: ExportReport.CoverLeftOut

        /// That it can't, why, and what to do where choosing artwork
        /// helps.
        var sentence: String {
            let one = mixes == 1
            let made = one ? "the mix" : "the \(ExportPlan.mixes(mixes))"
            let cantGoOn = "so it can't go on \(made) made before it."
            switch why {
            case .notAPicture:
                return "\(song)'s new artwork isn't a picture PracticeKit can read, \(cantGoOn) "
                    + "To change it, choose \(song) in the sidebar, then Song › Choose "
                    + "Artwork…; the next export gives \(one ? "it" : "them") the artwork."
            case .fileUnreadable:
                return "\(song)'s new artwork couldn't be read from your library's disk, "
                    + "\(cantGoOn) Check that your library's disk is connected, then export "
                    + "again."
            }
        }
    }
}
