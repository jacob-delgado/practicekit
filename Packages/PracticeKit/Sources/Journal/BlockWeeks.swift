import Foundation

/// A song's week: the time spent on it, and its best tempo held for the
/// clean runs in a row a step passes on.
public struct SongWeek: Equatable, Sendable {
    /// The seconds spent in the steps that played it.
    public let seconds: TimeInterval
    /// Its best tempo held for that many clean warm runs in a row of the
    /// whole song, at the slowest of them, in BPM; nil when no such run
    /// had a tempo.
    public let heldBPM: Int?
    /// The section played alone that held the fastest tempo for that many
    /// clean warm runs in a row; nil when none did.
    public let bestSection: HeldSection?

    /// `seconds` spent on the song, the whole of it held at `heldBPM`, and
    /// `bestSection` the fastest of its sections played alone.
    public init(seconds: TimeInterval, heldBPM: Int?, bestSection: HeldSection? = nil) {
        self.seconds = seconds
        self.heldBPM = heldBPM
        self.bestSection = bestSection
    }
}

/// A section of a song played alone, and its tempo held for clean runs in
/// a row.
public struct HeldSection: Equatable, Sendable {
    /// The section's name when it was played: "Chorus".
    public let name: String
    /// Its tempo held for clean runs in a row, in BPM.
    public let bpm: Int

    /// The section called `name`, held at `bpm`.
    public init(name: String, bpm: Int) {
        self.name = name
        self.bpm = bpm
    }
}

/// One week of a practice block, for the Journal's 12-week view
/// (docs/design.md, *Journal*).
public struct BlockWeek: Equatable, Sendable {
    /// The week in its block, from 1.
    public let number: Int
    /// Its first day.
    public let start: Date
    /// Days with ten minutes or more, and days with less.
    public let fullDays: Int, shortDays: Int
    /// Whether a session that week had a scale step: the week's scale
    /// figure is the gate's parts passed, read from the scale path.
    public let practicedScales: Bool
    /// Each song learned that week, by path: the time on its step, eyes
    /// closed, or a short session's one item on it, and its tempo held for
    /// clean runs in a row there, cold runs aside. A review plays older
    /// work, so it isn't counted. See ``mostPracticedSong(fullSpeeds:)``.
    public let songs: [String: SongWeek]
    /// Whether the week's practice days reached the weekly goal.
    public let metGoal: Bool

    /// Week `number` from `start`, as practiced.
    public init(
        number: Int, start: Date, fullDays: Int, shortDays: Int, practicedScales: Bool,
        songs: [String: SongWeek], metGoal: Bool
    ) {
        self.number = number
        self.start = start
        self.fullDays = fullDays
        self.shortDays = shortDays
        self.practicedScales = practicedScales
        self.songs = songs
        self.metGoal = metGoal
    }

    /// The days of the week after the day containing `date`: all seven
    /// for a week ahead, none for one past. Today is a day past, its
    /// practice still to be counted in.
    public func daysToCome(at date: Date, calendar: Calendar = .current) -> Int {
        let daysIn =
            calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: date)
            ).day ?? 0
        return min(max(6 - daysIn, 0), 7)
    }
}

extension Journal {
    /// Every week of the block `date` falls in, from its first, weeks
    /// counted from the person's first session like ``blockPosition``.
    /// Empty before they first practiced. A week met the goal when it had
    /// `goalDays` practice days, short ones included. A song's tempo is
    /// the one held for `inARow` clean runs in a row of the whole song, as
    /// Progress charts it: one lucky run would overstate it, and a clean
    /// chorus, or a loop, is not a clean song.
    public func blockWeeks(
        for person: Person, at date: Date, blockWeeks: Int, goalDays: Int, inARow: Int,
        calendar: Calendar = .current
    ) throws -> [BlockWeek] {
        guard
            let position = try blockPosition(
                for: person, at: date, blockWeeks: blockWeeks, calendar: calendar),
            let first = try sessions(
                for: person, in: DateInterval(start: .distantPast, end: .distantFuture)
            ).first,
            let blockStart = calendar.date(
                byAdding: .day, value: (position.block - 1) * blockWeeks * 7,
                to: calendar.startOfDay(for: first.startedAt))
        else { return [] }
        let spent = try timeInSteps(for: person)
        let coverages = try coverages(of: person)
        return try (0..<blockWeeks).compactMap { index in
            guard let start = calendar.date(byAdding: .day, value: index * 7, to: blockStart),
                let end = calendar.date(byAdding: .day, value: 7, to: start)
            else { return nil }
            let week = DateInterval(start: start, end: end)
            let practice = try practiceDays(for: person, in: week, calendar: calendar)
            let full = practice.values.filter { $0 == .full }.count
            let steps = try days(for: person, in: week, calendar: calendar)
                .flatMap(\.sessions).flatMap(\.orderedSteps)
            return BlockWeek(
                number: index + 1, start: start, fullDays: full, shortDays: practice.count - full,
                // Planned isn't practiced.
                practicedScales: steps.contains { $0.kind == "scale" && $0.wasReached },
                songs: Self.songs(
                    in: steps.filter { $0.playsTheSessionsSong && $0.wasReached },
                    spent: spent, coverages: coverages, inARow: inARow, calendar: calendar),
                metGoal: goalDays > 0 && practice.count >= goalDays)
        }
    }

    /// The seconds `person` spent in each step, pauses left out, by its
    /// session and place.
    private func timeInSteps(for person: Person) throws -> [StepPlace: TimeInterval] {
        try stepTimes(for: person).reduce(into: [:]) { spent, time in
            spent[StepPlace(session: time.sessionID, order: time.order)] = time.actualSeconds
        }
    }

    /// The time in `steps`, as `spent` has it or else from entering to
    /// leaving, and the best tempo they held for `inARow` clean runs in a
    /// row over the whole song, as `coverages` say, by the path of the
    /// song each step's session works on.
    private static func songs(
        in steps: [SessionStep], spent: [StepPlace: TimeInterval], coverages: Coverages,
        inARow: Int, calendar: Calendar
    ) -> [String: SongWeek] {
        var weeks: [String: SongWeek] = [:]
        for step in steps {
            guard let session = step.session, let song = session.songPath else { continue }
            let stretches = coverages.stretches(of: step)
            let held = stretches.filter { $0.coverage == .wholeSong }
                .flatMap { heldTempos(of: $0.reps, inARow: inARow, calendar: calendar) }
                .map { $0.1 }
            let sections = stretches.compactMap { stretch -> HeldSection? in
                guard case .section(_, let name) = stretch.coverage,
                    let bpm = heldTempos(of: stretch.reps, inARow: inARow, calendar: calendar)
                        .map({ $0.1 }).max()
                else { return nil }
                return HeldSection(name: name, bpm: bpm)
            }
            let seconds =
                spent[StepPlace(session: session.id, order: step.order)] ?? step.secondsSpent
            let before = weeks[song]
            weeks[song] = SongWeek(
                seconds: (before?.seconds ?? 0) + seconds,
                heldBPM: ([before?.heldBPM].compactMap { $0 } + held).max(),
                bestSection: ([before?.bestSection].compactMap { $0 } + sections)
                    .max { $0.bpm < $1.bpm })
        }
        return weeks
    }
}

/// A step by its session and its place there, as ``StepTime`` keeps it.
private struct StepPlace: Hashable {
    let session: UUID
    let order: Int
}

extension BlockWeek {
    /// The path of the song worked on longest that week, whether or not it
    /// has a figure; by path on a tie, so the same week always names the
    /// same song.
    public var songWorkedOnLongest: String? {
        songs.max { ($0.value.seconds, $1.key) < ($1.value.seconds, $0.key) }?.key
    }

    /// The song worked on longest that week, with its held tempo against
    /// its full speed, given each song's full speed in BPM by path: what
    /// the week did for the song being learned. By time, since clean runs
    /// favor a song already known and reps favor a short loop. Nil when
    /// its full speed or held tempo isn't known, rather than another
    /// song's figure.
    public func mostPracticedSong(fullSpeeds: [String: Int]) -> SongTempo? {
        guard let path = songWorkedOnLongest, let bpm = songs[path]?.heldBPM,
            let fullSpeed = fullSpeeds[path], fullSpeed > 0
        else { return nil }
        return SongTempo(path: path, bpm: bpm, fullSpeedBPM: fullSpeed)
    }
}

extension BlockWeek {
    /// The fastest section of the song worked on longest, played alone,
    /// against the song's full speed, when the whole song has no figure
    /// that week: a week of section work isn't a lost week, nor a clean
    /// song. Nil when the whole song has a figure, or no section held.
    public func sectionAlone(fullSpeeds: [String: Int]) -> SectionTempo? {
        guard mostPracticedSong(fullSpeeds: fullSpeeds) == nil,
            let path = songWorkedOnLongest, let section = songs[path]?.bestSection,
            let fullSpeed = fullSpeeds[path], fullSpeed > 0
        else { return nil }
        return SectionTempo(
            name: section.name,
            tempo: SongTempo(path: path, bpm: section.bpm, fullSpeedBPM: fullSpeed))
    }
}

/// A section played alone, its held tempo against its song's full speed.
public struct SectionTempo: Equatable, Sendable {
    /// The section's name: "Chorus".
    public let name: String
    /// Its held tempo, against the song's full speed.
    public let tempo: SongTempo

    /// The section called `name`, at `tempo`.
    public init(name: String, tempo: SongTempo) {
        self.name = name
        self.tempo = tempo
    }
}

/// A song's held tempo against its full speed.
public struct SongTempo: Equatable, Sendable {
    /// The song's path in the library.
    public let path: String
    /// Its tempo held for clean runs in a row, in BPM.
    public let bpm: Int
    /// Its tempo at full speed, in BPM.
    public let fullSpeedBPM: Int

    /// The song at `path`, played at `bpm` of `fullSpeedBPM`.
    public init(path: String, bpm: Int, fullSpeedBPM: Int) {
        self.path = path
        self.bpm = bpm
        self.fullSpeedBPM = fullSpeedBPM
    }

    /// The tempo as a share of full speed: 0.5 at half speed.
    public var share: Double { Double(bpm) / Double(fullSpeedBPM) }

    /// The tempo's share of full speed as it is said; nil when either is
    /// no tempo at all.
    public var fullSpeedShare: FullSpeedShare? {
        FullSpeedShare(bpm: bpm, fullSpeedBPM: fullSpeedBPM)
    }

    /// The tempo against full speed, in words: "84 of 92 BPM", "92 BPM,
    /// full speed", "96 BPM, past full speed (92)".
    public var said: String {
        if bpm > fullSpeedBPM { return "\(bpm) BPM, past full speed (\(fullSpeedBPM))" }
        if bpm == fullSpeedBPM { return "\(bpm) BPM, full speed" }
        return "\(bpm) of \(fullSpeedBPM) BPM"
    }
}

/// A tempo's share of its song's full speed, as said: below it, a whole
/// percent never rounded up to 100, which would read as there; at or past
/// it, full speed, as a share over 100 reads as a figure to beat.
public enum FullSpeedShare: Equatable, Sendable {
    /// Below full speed, in whole percent, at most 99.
    case percent(Int)
    /// At full speed or past it.
    case full

    /// `bpm` against `fullSpeedBPM`; nil when either is no tempo at all,
    /// as a report from another Mac can say.
    public init?(bpm: Int, fullSpeedBPM: Int) {
        guard bpm > 0, fullSpeedBPM > 0 else { return nil }
        guard bpm < fullSpeedBPM else {
            self = .full
            return
        }
        let share = min(max(Double(bpm) / Double(fullSpeedBPM), 0), 0.99)
        self = .percent(min(99, Int((share * 100).rounded())))
    }

    /// "78%", or "full speed".
    public var said: String {
        switch self {
        case .percent(let percent): "\(percent)%"
        case .full: "full speed"
        }
    }

    /// As a figure in a row of them: "78%", or "Full".
    public var figure: String {
        switch self {
        case .percent(let percent): "\(percent)%"
        case .full: "Full"
        }
    }
}
