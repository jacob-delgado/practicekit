import Foundation
import PracticeVocabulary

/// A day's cold run of a whole song: the day's first play, unwarmed, which
/// shows what stuck from the last day.
public struct ColdRunPoint: Equatable, Sendable {
    /// The start of the day.
    public let day: Date
    /// Beats per minute: the song's tempo at the speed played.
    public let bpm: Int
    /// Whether it was clean.
    public let isClean: Bool
    /// Whether the song's guitar part was heard or left for the person.
    public let guitar: GuitarPart
    /// Whether Key moved the song off the band's key: a move that made up
    /// for the song's tuning isn't kept as one.
    public let keyShifted: Bool

    /// A cold run on `day` at `bpm`, clean or not, with the guitar `guitar`,
    /// in the song's key unless `keyShifted`.
    public init(day: Date, bpm: Int, isClean: Bool, guitar: GuitarPart, keyShifted: Bool = false) {
        self.day = day
        self.bpm = bpm
        self.isClean = isClean
        self.guitar = guitar
        self.keyShifted = keyShifted
    }

    /// Whether it tried playing the song alone at `fullSpeed`
    /// (``PlayingAlone``).
    func triesAlone(atFullSpeed fullSpeed: Int) -> Bool {
        PlayingAlone.isTried(
            atBPM: bpm, fullSpeedBPM: fullSpeed, guitar: guitar, offTheBandsKey: keyShifted)
    }
}

/// What playing a song alone asks of a run of the whole song to its
/// tracks, clean or not (docs/design.md, *The method*): the one rule for a
/// cold run the journal keeps (``ColdRunPoint``) and for the run just
/// played, which the coach says before the journal has it.
public enum PlayingAlone {
    /// Whether a run at `bpm` of a song at `fullSpeedBPM` tried it: at
    /// full speed or past it, with the song's guitar off so the person
    /// played its part, and not `offTheBandsKey`.
    public static func isTried(
        atBPM bpm: Int, fullSpeedBPM: Int, guitar: GuitarPart, offTheBandsKey: Bool
    ) -> Bool {
        bpm >= fullSpeedBPM && guitar == .silent && !offTheBandsKey
    }
}

/// How far a song is past full speed (docs/design.md, *The method*): first
/// 5 clean in a row at its own tempo, then a clean cold run of the whole
/// song at that tempo or faster with the guitar off, on as many days as
/// the method asks, each after the day it first held full speed, and no
/// such cold run missed since: a miss starts the count again. A cold run
/// slower, with the guitar heard or with Key moved neither counts nor
/// starts it again. A
/// cold run comes before the day's reps, so one on that day came before it.
public enum FullSpeedStage: Equatable, Sendable {
    /// Not yet held at full speed.
    case belowFullSpeed
    /// Held at full speed since `since`, the start of the day it first
    /// was, with `coldRunDays` days after it of a clean cold run at full
    /// speed with the guitar off since the last missed one, fewer than
    /// needed.
    case atFullSpeed(since: Date, coldRunDays: Int)
    /// Held at full speed, and played alone cold on enough days: the
    /// person can play the song.
    case ready

    /// The stage of a song at `fullSpeedBPM`, from each day's held tempo
    /// and its cold runs, ever; `coldRunDaysNeeded` days of cold runs make
    /// it ready.
    public init(
        held: [DayTempo], coldRuns: [ColdRunPoint], fullSpeedBPM: Int, coldRunDaysNeeded: Int
    ) {
        guard
            let counted = ColdRunDays(held: held, coldRuns: coldRuns, fullSpeedBPM: fullSpeedBPM)
        else {
            self = .belowFullSpeed
            return
        }
        self =
            counted.clean.count >= coldRunDaysNeeded
            ? .ready : .atFullSpeed(since: counted.heldSince, coldRunDays: counted.clean.count)
    }
}

/// A song's cold runs that try it alone (``PlayingAlone``) after the day
/// it first held full speed, as ``FullSpeedStage`` counts them.
public struct ColdRunDays: Equatable, Sendable {
    /// The start of the day the song first held full speed.
    public let heldSince: Date
    /// Whether any cold run has tried the song alone since.
    public let anyTried: Bool
    /// The days of a clean one since the last missed one, oldest first.
    public let clean: [Date]

    /// The cold runs of a song at `fullSpeedBPM`, from each day's held
    /// tempo and its cold runs, ever; nil while it hasn't held full speed.
    public init?(held: [DayTempo], coldRuns: [ColdRunPoint], fullSpeedBPM: Int) {
        guard let firstDay = held.filter({ $0.bpm >= fullSpeedBPM }).map(\.day).min() else {
            return nil
        }
        let tries =
            coldRuns
            .filter { $0.day > firstDay && $0.triesAlone(atFullSpeed: fullSpeedBPM) }
            .sorted { $0.day < $1.day }
        heldSince = firstDay
        anyTried = !tries.isEmpty
        clean = Set(tries.reversed().prefix { $0.isClean }.map(\.day)).sorted()
    }
}

extension Journal {
    /// Each song's cold run of the whole song each day in `interval` with
    /// a tempo, clean or not, the day's first, oldest first, by song:
    /// where the song stood before warming up, which the held line, warm
    /// reps only, leaves out. A cold run over a part or a loop is not the
    /// song's.
    public func coldRuns(
        for person: Person, in interval: DateInterval, calendar: Calendar = .current
    ) throws -> [SongID: [ColdRunPoint]] {
        let days = DayNumber.rawValues(beginningIn: interval, in: calendar)
        return coldRuns(
            of: try context.fetch(SessionsWanted(of: person, days: days).oldestFirst()),
            calendar: calendar)
    }

    /// `sessions`' cold runs, as ``coldRuns(for:in:calendar:)`` reads
    /// them, by song, each day starting where `calendar` starts it.
    public func coldRuns(
        of sessions: [PracticeSession], calendar: Calendar = .current
    ) -> [SongID: [ColdRunPoint]] {
        var cold = ColdRunsByDay()
        for session in sessions {
            cold.add(SessionFacts(session), at: session.song?.tempo)
        }
        return cold.points(in: calendar)
    }

}

/// Each song's days whose cold run was played over a section or a loop
/// and none over the whole song, gathered a session at a time: no point
/// on the song's line, but a day to say so for, rather than say nothing.
/// One to the click alone is neither.
struct ColdRunsOverALoop {
    private var looped: [SongID: Set<DayNumber>] = [:]
    private var whole: [SongID: Set<DayNumber>] = [:]

    /// Each song's such days, in order, each starting where `calendar`
    /// starts it.
    func days(in calendar: Calendar) -> [SongID: [Date]] {
        looped.reduce(into: [:]) { days, entry in
            let apart = entry.value.subtracting(whole[entry.key] ?? []).sorted()
            if !apart.isEmpty { days[entry.key] = apart.map { $0.start(in: calendar) } }
        }
    }

    /// Adds `session`'s day, by what its cold runs were over.
    mutating func add(_ session: SessionFacts) {
        guard let song = session.song else { return }
        let over = session.coldRunsOver
        if over.wholeSong { whole[song, default: []].insert(session.day) }
        if over.aPart { looped[song, default: []].insert(session.day) }
    }
}

/// Each song's cold runs of the whole song, the day's first, gathered a
/// session at a time, as ``Journal/coldRuns(for:in:calendar:)`` reads
/// them.
struct ColdRunsByDay {
    /// A day's cold run: the rep, read at its song's tempo then.
    private struct ColdRun {
        let rep: RepFacts
        let bpm: Int
    }

    private var days: [SongID: [DayNumber: ColdRun]] = [:]

    /// Each song's points, oldest first, each day starting where
    /// `calendar` starts it.
    func points(in calendar: Calendar) -> [SongID: [ColdRunPoint]] {
        days.mapValues { days in
            days.sorted { $0.key < $1.key }.map { day, run in
                ColdRunPoint(
                    day: day.start(in: calendar), bpm: run.bpm, isClean: run.rep.isClean,
                    guitar: run.rep.isGuitarOff ? .silent : .heard,
                    keyShifted: run.rep.keyShiftSemitones != 0)
            }
        }
    }

    /// Adds `session`'s cold run of its whole song with a tempo, read at
    /// `tempo`, its song's, on its day.
    mutating func add(_ session: SessionFacts, at tempo: SongTempo?) {
        guard let song = session.song, let rep = session.wholeSongColdRun,
            let bpm = rep.speed.flatMap({ tempo?.bpm(atSpeed: $0) }),
            // The day's first, should a day hold two.
            days[song]?[session.day] == nil
        else { return }
        days[song, default: [:]][session.day] = ColdRun(rep: rep, bpm: bpm)
    }
}
