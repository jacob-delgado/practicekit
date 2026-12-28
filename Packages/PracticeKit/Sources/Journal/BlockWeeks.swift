import Foundation
import PracticeVocabulary
import SwiftData

/// A song's week: the time spent on it, and its best tempo held for the
/// clean runs in a row a step passes on.
public struct SongWeek: Equatable, Sendable {
    /// The seconds spent in the steps that played it, as they were
    /// paced, pauses left out. Of the steps not paced, whose span says
    /// only how long they took at most (``KeptStepTime``), only the one
    /// a Stop or a Quit cut short adds: its share of the session's
    /// practiced time.
    public let seconds: TimeInterval
    /// Its best tempo held for that many clean warm runs in a row of the
    /// whole song, at the slowest of them, in BPM; nil when no such run
    /// had a tempo.
    public let heldBPM: Int?
    /// The section played alone that held the fastest tempo for that many
    /// clean warm runs in a row; nil when none did.
    public let bestSection: HeldSection?
    /// The song's full speed now, in BPM, which its held tempos read
    /// against; nil while it has no tempo.
    public let fullSpeedBPM: Int?

    /// `seconds` spent on the song, the whole of it held at `heldBPM`,
    /// `bestSection` the fastest of its sections played alone, its full
    /// speed `fullSpeedBPM`.
    public init(
        seconds: TimeInterval, heldBPM: Int?, bestSection: HeldSection? = nil,
        fullSpeedBPM: Int? = nil
    ) {
        self.seconds = seconds
        self.heldBPM = heldBPM
        self.bestSection = bestSection
        self.fullSpeedBPM = fullSpeedBPM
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
    /// Each song learned that week: the time on its step, eyes
    /// closed, or a short session's one item on it, and its tempo held for
    /// clean runs in a row there, cold runs aside. A review plays older
    /// work, so it isn't counted. See ``mostPracticedSong``.
    public let songs: [SongID: SongWeek]
    /// Whether the week's practice days reached the weekly goal.
    public let metGoal: Bool

    /// Week `number` from `start`, as practiced.
    public init(
        number: Int, start: Date, fullDays: Int, shortDays: Int, practicedScales: Bool,
        songs: [SongID: SongWeek], metGoal: Bool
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
            DayNumber(date, in: calendar).rawValue - DayNumber(start, in: calendar).rawValue
        return min(max(6 - daysIn, 0), 7)
    }
}

extension Journal {
    /// The weeks a part of a block's long read reads: a block of 12 on a
    /// decade's history took 66 ms in one turn of the main actor, over
    /// the 50 a turn aims at.
    static let blockWeeksAPart = 4

    /// Every week of the block `date` falls in, from its first, weeks
    /// counted from the day of the person's first session with practice
    /// in it like
    /// ``blockPosition``, each session and play counted as practice on
    /// the day it counts for.
    /// Empty before they first practiced. A week met the goal when it had
    /// `goalDays` practice days, short ones included. A song's tempo is
    /// the one held for `inARow` clean runs in a row of the whole song, as
    /// Progress charts it: one lucky run would overstate it, and a clean
    /// chorus, or a loop, is not a clean song.
    ///
    /// A long read: ``blockWeeksAPart`` weeks a part, each read afresh in
    /// a context of its own that never saves, with `between` run between
    /// parts, the main actor's turn (a yield, unless a caller times it).
    /// Throws `CancellationError` once its task is cancelled or their
    /// removal begins.
    public func blockWeeks(
        for person: Person, at date: Date, blockWeeks: Int, goalDays: Int, inARow: Int,
        calendar: Calendar = .current, between: () async throws -> Void = { await Task.yield() }
    ) async throws -> [BlockWeek] {
        try await readAtLength(of: person) { read in
            let reading = readingContext()
            // The first session as blockPosition reads it, not every
            // session to take the first.
            guard let first = try Self.firstSessionDay(of: person, in: reading),
                let position = Self.blockPosition(
                    of: DayNumber(date, in: calendar), from: first, blockWeeks: blockWeeks)
            else { return [] }
            let block = BlockReading(
                person: person, firstDay: first.rawValue + (position.block - 1) * blockWeeks * 7,
                goalDays: goalDays, inARow: inARow, calendar: calendar, reading: reading)
            var weeks: [BlockWeek] = []
            for part in stride(from: 0, to: blockWeeks, by: Self.blockWeeksAPart) {
                if part > 0 { try await between() }
                try read.checkCancellation()
                weeks += try block.weeks(part..<min(part + Self.blockWeeksAPart, blockWeeks))
            }
            return weeks
        }
    }

    /// The time in `steps` (``practicedSeconds(of:)``), and the best
    /// tempo they held for `inARow` clean runs in a row over the whole
    /// song, as their reps say, by the song each step's session works on.
    fileprivate static func songs(in steps: [SessionStep], inARow: Int) -> [SongID: SongWeek] {
        var weeks: [SongID: SongWeek] = [:]
        for step in steps {
            guard let song = step.session.songID else { continue }
            let stretches = step.stretches
            let held = stretches.filter { $0.coverage == .wholeSong }
                .flatMap { heldTempos(of: $0.reps, inARow: inARow) }
            let sections = stretches.compactMap { stretch -> HeldSection? in
                guard case .section(_, let name) = stretch.coverage,
                    let bpm = heldTempos(of: stretch.reps, inARow: inARow).max()
                else { return nil }
                return HeldSection(name: name, bpm: bpm)
            }
            let seconds = Self.practicedSeconds(of: step)
            let before = weeks[song]
            weeks[song] = SongWeek(
                seconds: (before?.seconds ?? 0) + seconds,
                heldBPM: ([before?.heldBPM].compactMap { $0 } + held).max(),
                bestSection: ([before?.bestSection].compactMap { $0 } + sections)
                    .max { $0.bpm < $1.bpm },
                fullSpeedBPM: step.session.song?.tempo.fullSpeedBPM)
        }
        return weeks
    }

    /// The seconds `step` was practiced: as its session paced it; for the
    /// step a session was stopped or quit on, by Stop, a Quit, its
    /// window closing or its person removed, the session's practiced
    /// time, pauses left out, that its paced steps leave, at most the
    /// step's span, which a Stop asked while paused stretches over the
    /// whole pause (#577). None for any other: a step passed through,
    /// which holds a few seconds at most, and every step of a session the
    /// app crashed in: its step on was never left, so what its paced
    /// steps leave can't be told to be that step's own, and its span takes
    /// in the steps after its first visit.
    private static func practicedSeconds(of step: SessionStep) -> TimeInterval {
        switch step.timeTaken {
        case .paced(let seconds): return seconds
        case .unknown: return 0
        case .atMost(let span):
            guard step.wasCutShortByAStopOrQuit, let practiced = step.session.practicedSeconds
            else {
                return 0
            }
            let paced = step.session.orderedSteps.compactMap(\.actualSeconds).reduce(0, +)
            return min(span, max(0, practiced - paced))
        }
    }
}

/// A block's weeks as one long read reads them, in its own context.
@MainActor
private struct BlockReading {
    let person: Person
    /// The block's first day, a ``DayNumber`` raw value.
    let firstDay: Int
    let goalDays: Int
    let inARow: Int
    let calendar: Calendar
    let reading: ModelContext

    /// The block's weeks `numbers`, counted from 0, read afresh in three
    /// fetches by their days: their sessions with their steps and reps,
    /// their plays counted as practice, and their lessons.
    func weeks(_ numbers: Range<Int>) throws -> [BlockWeek] {
        let weeks = numbers.compactMap { index -> (Int, DayNumber)? in
            DayNumber(rawValue: firstDay + index * 7).map { (index, $0) }
        }
        guard let first = weeks.first?.1.rawValue, let last = weeks.last?.1.rawValue else {
            return []
        }
        let span = first..<last + 7
        let sessions = try Journal.withReps(
            SessionsWanted(of: person, days: span).oldestFirst(), in: reading)
        let plays = try reading.fetch(Journal.countedPlaysWanted(of: person, days: span))
        let lessons = try reading.fetch(Journal.lessonsWanted(of: person, days: span))
        return weeks.map { index, start in
            let days = start.rawValue..<start.rawValue + 7
            let journalDays = Journal.days(
                of: sessions.filter { days.contains($0.dayValue) },
                plays: plays.filter { days.contains($0.dayValue) }, calendar: calendar)
            let lessonDays = lessons.map(\.day).filter { days.contains($0.rawValue) }
            return week(
                index + 1, from: start.start(in: calendar), days: journalDays,
                lessonDays: Set(lessonDays))
        }
    }

    /// Week `number`, beginning on `start`: `days` and `lessonDays`.
    private func week(
        _ number: Int, from start: Date, days: [JournalDay], lessonDays: Set<DayNumber>
    ) -> BlockWeek {
        let practice = Journal.practiceDays(in: days, lessonDays: lessonDays)
        let full = practice.values.filter { $0 == .full }.count
        let steps = days.flatMap(\.sessions).flatMap(\.orderedSteps)
        return BlockWeek(
            number: number, start: start, fullDays: full, shortDays: practice.count - full,
            // Planned isn't practiced.
            practicedScales: steps.contains { $0.kind == .scale && $0.wasReached },
            songs: Journal.songs(
                in: steps.filter { $0.playsTheSessionsSong && $0.wasReached }, inARow: inARow),
            metGoal: goalDays > 0 && practice.count >= goalDays)
    }
}

extension BlockWeek {
    /// The song worked on longest that week, whether or not it has a
    /// figure; by ID on a tie, so the same week always names the same
    /// song. Only songs whose every step counted no time tie in practice
    /// (passed through, or in a session the app crashed in), and their
    /// time gives no reason to prefer one, so a fixed order is as good as
    /// any.
    public var songWorkedOnLongest: SongID? {
        songs.max {
            ($0.value.seconds, $1.key.folderName) < ($1.value.seconds, $0.key.folderName)
        }?.key
    }

    /// The song worked on longest that week, with its held tempo against
    /// its full speed: what the week did for the song being learned. By
    /// time, since clean runs favor a song already known and reps favor a
    /// short loop. Nil when its full speed or held tempo isn't known,
    /// rather than another song's figure.
    public var mostPracticedSong: HeldTempo? {
        guard let song = songWorkedOnLongest, let bpm = songs[song]?.heldBPM,
            let fullSpeed = songs[song]?.fullSpeedBPM, fullSpeed > 0
        else { return nil }
        return HeldTempo(song: song, bpm: bpm, fullSpeedBPM: fullSpeed)
    }
}

extension BlockWeek {
    /// The fastest section of the song worked on longest, played alone,
    /// against the song's full speed, when the whole song has no figure
    /// that week: a week of section work isn't a lost week, nor a clean
    /// song. Nil when the whole song has a figure, or no section held.
    public var sectionAlone: SectionTempo? {
        guard mostPracticedSong == nil,
            let song = songWorkedOnLongest, let section = songs[song]?.bestSection,
            let fullSpeed = songs[song]?.fullSpeedBPM, fullSpeed > 0
        else { return nil }
        return SectionTempo(
            name: section.name,
            tempo: HeldTempo(song: song, bpm: section.bpm, fullSpeedBPM: fullSpeed))
    }
}

/// A section played alone, its held tempo against its song's full speed.
public struct SectionTempo: Equatable, Sendable {
    /// The section's name: "Chorus".
    public let name: String
    /// Its held tempo, against the song's full speed.
    public let tempo: HeldTempo

    /// The section called `name`, at `tempo`.
    public init(name: String, tempo: HeldTempo) {
        self.name = name
        self.tempo = tempo
    }
}

/// A song's held tempo against its full speed.
public struct HeldTempo: Equatable, Sendable {
    /// The song.
    public let song: SongID
    /// Its tempo held for clean runs in a row, in BPM.
    public let bpm: Int
    /// Its tempo at full speed, in BPM.
    public let fullSpeedBPM: Int

    /// `song`, played at `bpm` of `fullSpeedBPM`.
    public init(song: SongID, bpm: Int, fullSpeedBPM: Int) {
        self.song = song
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
