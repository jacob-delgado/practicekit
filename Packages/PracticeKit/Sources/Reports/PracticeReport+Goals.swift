import Foundation
import Journal
import PracticeVocabulary

extension PracticeReport {
    /// A song as a report names it: by its identity in the person's
    /// library, which tells two songs of one title apart, and its name.
    public struct Song: Codable, Hashable, Sendable {
        /// The song's identity in the person's library.
        public let id: SongID
        /// What it's called: "Basket Case".
        public let name: String
        /// Who it's by, as its tags say: "Green Day"; nil when they say
        /// no one.
        public let artist: String?
        /// How long its recording lasts, in seconds; nil for a song gone
        /// from the library.
        public let lengthSeconds: Double?

        /// The song `id`, called `name`, by `artist`, or no one known,
        /// `lengthSeconds` long, if known.
        public init(
            id: SongID, name: String, artist: String? = nil, lengthSeconds: Double? = nil
        ) {
            self.id = id
            self.name = name
            let artist = artist?.trimmingCharacters(in: .whitespaces)
            self.artist = artist?.isEmpty == false ? artist : nil
            self.lengthSeconds = lengthSeconds
        }

        /// Whether it comes before `other` in a list: by name, A to Z,
        /// whatever the case; two of one name by artist, one by no one
        /// first, then by their identities, so the order is the same each
        /// time.
        func precedes(_ other: Song) -> Bool {
            let byName = name.localizedCaseInsensitiveCompare(other.name)
            guard byName == .orderedSame else { return byName == .orderedAscending }
            switch (artist, other.artist) {
            case (nil, .some): return true
            case (.some, nil): return false
            case (let artist?, let otherArtist?):
                let byArtist = artist.localizedCaseInsensitiveCompare(otherArtist)
                if byArtist != .orderedSame { return byArtist == .orderedAscending }
            case (nil, nil): break
            }
            return id.uuid.uuidString < other.id.uuid.uuidString
        }

        /// Whether it's called what `other` is, whatever the case: "Basket
        /// Case" and "basket case" read as one title.
        func isCalled(as other: Song) -> Bool {
            name.localizedCaseInsensitiveCompare(other.name) == .orderedSame
        }
    }

    /// A part of a song: a section, by its identity in the person's
    /// library and its name.
    public struct Part: Codable, Hashable, Sendable {
        /// The section's identity in the person's library.
        public let id: SectionID
        /// What it's called: "Chorus".
        public let name: String

        /// The section `id`, called `name`.
        public init(id: SectionID, name: String) {
            self.id = id
            self.name = name
        }
    }

    /// What the review calls `song`: its title, and, where another song
    /// the report names shares that title, whatever the case, what tells
    /// them apart. Who it's by, "Basket Case by Green Day"; and where
    /// that's another's of the title too, or it's by no one, its length,
    /// "Wonderwall by Oasis (4:18)", "Basket Case (3:10)", where it isn't
    /// theirs as well. Its artist and length are found by its identity
    /// among the songs the report names, as a take's or a mark's may
    /// name it by title alone.
    public func name(of song: Song) -> String {
        let known = songsNamed
        let song = Self.fullest(song, among: known)
        let namesakes = known.filter { $0.id != song.id && $0.isCalled(as: song) }
            .map { Self.fullest($0, among: known) }
        guard !namesakes.isEmpty else { return song.name }
        let by = song.artist.map { " by \($0)" } ?? ""
        // No artist tells a song by no one apart, even from one by someone.
        let alike =
            song.artist == nil ? namesakes : namesakes.filter { Self.byTheSameArtist($0, as: song) }
        guard !alike.isEmpty, let length = Self.length(of: song),
            !alike.contains(where: { Self.length(of: $0) == length })
        else { return song.name + by }
        return "\(song.name)\(by) (\(length))"
    }

    /// Whether `one` and `other` are by the same artist, whatever the
    /// case; false where either is by no one.
    private static func byTheSameArtist(_ one: Song, as other: Song) -> Bool {
        guard let artist = one.artist, let otherArtist = other.artist else { return false }
        return artist.localizedCaseInsensitiveCompare(otherArtist) == .orderedSame
    }

    /// How long `song` lasts as the review says it, "4:18"; nil where
    /// unknown.
    private static func length(of song: Song) -> String? {
        song.lengthSeconds.map {
            Duration.seconds($0.rounded(.down)).formatted(.time(pattern: .minuteSecond))
        }
    }

    /// `song` with whatever the report knows of it, by its identity, from
    /// any of `known`: who it's by and how long it lasts.
    private static func fullest(_ song: Song, among known: [Song]) -> Song {
        let same = known.filter { $0.id == song.id }
        return Song(
            id: song.id, name: song.name,
            artist: song.artist ?? same.lazy.compactMap(\.artist).first,
            lengthSeconds: song.lengthSeconds ?? same.lazy.compactMap(\.lengthSeconds).first)
    }

    /// Every song the report or its reply names: practiced, at a status,
    /// marked, recorded or a goal's.
    private var songsNamed: [Song] {
        sessions.compactMap(\.song) + songs.map(\.song) + marks.map(\.song)
            + recordings.map(\.song) + suggestedGoals.compactMap { $0.target?.song }
    }

    /// The songs a reviewer's goal with a number can be for: those the
    /// report's sessions practiced, each once, A to Z.
    public var songsPracticed: [Song] {
        Set(sessions.compactMap(\.song)).sorted { $0.precedes($1) }
    }

    /// What a tempo goal on `song`, or a part of it, is measured against,
    /// from its sessions in the report: "Whole song: best held 84 BPM,
    /// full speed 92 BPM"; nil when neither is known. A number not above zero, from a damaged or made
    /// up report, is not known.
    public func tempoBasis(of song: SongID) -> String? {
        let played = sessions.filter { $0.song?.id == song }
        let held = played.compactMap(\.heldBPM).filter { $0 > 0 }.max()
        let fullSpeed = played.sorted { $0.startedAt < $1.startedAt }
            .compactMap(\.fullSpeedBPM).last { $0 > 0 }
        return switch (held, fullSpeed) {
        case (let held?, let fullSpeed?):
            "Whole song: best held \(held) BPM, full speed \(fullSpeed) BPM"
        case (let held?, nil): "Whole song: best held \(held) BPM"
        case (nil, let fullSpeed?): "Whole song: full speed \(fullSpeed) BPM"
        case (nil, nil): nil
        }
    }

    /// The sections of `song`, as its latest session in the report kept
    /// them: what a goal on one part of it can be on.
    public func sections(of song: SongID) -> [Part] {
        sessions.filter { $0.song?.id == song && $0.sections != nil }
            .max { $0.startedAt < $1.startedAt }?.sections ?? []
    }
}

extension PracticeReport.SuggestedGoal.Target {
    /// The number to reach in a goal of `kind`, `number`, on `song`, or
    /// its `part`, for a tempo or a clean streak; nil for a goal in words,
    /// a number not above zero, or a tempo or streak with no song.
    public init?(
        kind: Goal.Kind, number: Int?, song: PracticeReport.Song?,
        part: PracticeReport.Part? = nil
    ) {
        guard let number, number > 0 else { return nil }
        switch (kind, song) {
        case (.tempo, let song?): self = .tempo(song: song, bpm: number, part: part)
        case (.streak, let song?): self = .cleanStreak(song: song, count: number, part: part)
        case (.time, _): self = .minutes(number)
        case (.tempo, nil), (.streak, nil), (.text, _): return nil
        }
    }

    /// The kind of Today's goal it is.
    public var kind: Goal.Kind {
        switch self {
        case .tempo: .tempo
        case .cleanStreak: .streak
        case .minutes: .time
        }
    }

    /// The number to reach: a tempo, clean runs in a row, or minutes.
    public var number: Int {
        switch self {
        case .tempo(_, let bpm, _): bpm
        case .cleanStreak(_, let count, _): count
        case .minutes(let minutes): minutes
        }
    }

    /// The song a tempo or streak is on; nil for minutes.
    public var song: PracticeReport.Song? {
        switch self {
        case .tempo(let song, _, _), .cleanStreak(let song, _, _): song
        case .minutes: nil
        }
    }

    /// The part of its song a tempo or streak is on; nil for the whole
    /// song, and for minutes.
    public var part: PracticeReport.Part? {
        switch self {
        case .tempo(_, _, let part), .cleanStreak(_, _, let part): part
        case .minutes: nil
        }
    }
}

extension PracticeReport {
    /// The songs a report can name, as the journal keeps them, read at
    /// once: each one's title, who it's by and how long it lasts, which
    /// tell two songs of one title apart wherever the review names them
    /// (``PracticeReport/name(of:)``). A take shared with the report
    /// names its song through it, as its sessions do.
    public struct SongLookup: Sendable {
        private let credits: [SongID: SongCredits]

        /// The songs `journal` holds, ready or in the Trash.
        @MainActor
        public init(_ journal: Journal) throws {
            credits = try journal.songCredits()
        }

        /// The song `id` as a report names it; one the journal no longer
        /// holds is called ``SongNames/noneKept``.
        public subscript(id: SongID) -> Song {
            guard let song = credits[id] else { return Song(id: id, name: SongNames.noneKept) }
            return Song(
                id: id, name: song.title, artist: song.artist,
                lengthSeconds: song.recordingSeconds)
        }

        /// What each song is called, for a step's title.
        var names: SongNames {
            SongNames(credits.mapValues(\.title))
        }
    }
}
