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

        /// The song `id`, called `name`, by `artist`, or no one known.
        public init(id: SongID, name: String, artist: String? = nil) {
            self.id = id
            self.name = name
            let artist = artist?.trimmingCharacters(in: .whitespaces)
            self.artist = artist?.isEmpty == false ? artist : nil
        }

        /// Whether it comes before `other` in a list: by name, A to Z, and
        /// two of one name by their identities, so the order is the same
        /// each time.
        func precedes(_ other: Song) -> Bool {
            guard name == other.name else { return name < other.name }
            return id.uuid.uuidString < other.id.uuid.uuidString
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

    /// What the review calls `song`: its title, and who it's by where
    /// another song the report names shares that title, "Basket Case by
    /// Green Day", so the two are told apart.
    public func name(of song: Song) -> String {
        guard let artist = song.artist,
            songsNamed.contains(where: { $0.name == song.name && $0.id != song.id })
        else { return song.name }
        return "\(song.name) by \(artist)"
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
