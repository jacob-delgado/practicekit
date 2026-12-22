import Foundation
import Journal
import Practice
import PracticeVocabulary

/// What Progress shows of a range's sessions (docs/design.md,
/// *Progress*), gathered as the journal's long read hands over each
/// slice (`Journal.tempoHistory`), so no session is kept past its slice:
/// from every one, its steps paced; from those begun in the range, the
/// rest.
@MainActor
public struct RangeFigures {
    /// The range's days, up to the moment read.
    public let span: DateInterval
    /// The calendar its days are counted by.
    public let calendar: Calendar
    /// How many sessions began in the range.
    public private(set) var count = 0
    /// Each rated session's start and feeling.
    public private(set) var feelings: [(start: Date, feeling: PracticeSession.Feeling)] = []
    /// Each session's share of reps played clean, cold runs aside.
    public private(set) var clean: [SessionClean] = []
    /// Each day's seconds practiced and minutes planned in sessions.
    public private(set) var days: [Date: (seconds: Double, plannedMinutes: Int)] = [:]
    /// The reps read against their items, cold runs aside.
    public private(set) var itemReps: [BestTimes.Rep] = []
    /// Every rep, for what we noticed.
    public private(set) var reps: [Noticed.Rep] = []
    /// Every step paced as its session ended, ever.
    public private(set) var paced: [PacedStep] = []

    /// No sessions yet, of the range `span`, its days counted by
    /// `calendar`.
    public init(span: DateInterval, calendar: Calendar) {
        self.span = span
        self.calendar = calendar
    }

    /// Adds what Progress shows of each of `sessions`: its steps paced,
    /// and, begun in the range, the rest, `journal` reading its reps
    /// against their items.
    public mutating func add(_ sessions: [PracticeSession], from journal: Journal) {
        for session in sessions {
            paced += session.pacedSteps
            if span.start <= session.startedAt && session.startedAt < span.end {
                add(session, from: journal)
            }
        }
    }

    private mutating func add(_ session: PracticeSession, from journal: Journal) {
        count += 1
        if let feeling = session.feeling { feelings.append((session.startedAt, feeling)) }
        let reps = session.orderedSteps.flatMap(\.orderedReps)
        let warm = reps.filter { !$0.isColdRun }
        if !warm.isEmpty {
            clean.append(
                SessionClean(
                    date: session.startedAt,
                    share: Double(warm.filter(\.isClean).count) / Double(warm.count)))
        }
        let day = calendar.startOfDay(for: session.startedAt)
        days[day, default: (0, 0)].seconds += session.practicedSeconds ?? 0
        days[day, default: (0, 0)].plannedMinutes += session.plannedMinutes
        self.reps += reps.map {
            Noticed.Rep(at: $0.playedAt, isClean: $0.isClean, isColdRun: $0.isColdRun)
        }
        itemReps += journal.itemReps(of: session).flatMap { item, reps in
            reps.filter { !$0.isColdRun }.map {
                BestTimes.Rep(at: $0.playedAt, isClean: $0.isClean, item: item)
            }
        }
    }
}

/// A session's share of reps played clean, cold runs aside.
public struct SessionClean: Identifiable, Sendable {
    /// When it began.
    public let date: Date
    /// The share played clean, 0 to 1.
    public let share: Double
    /// Its start, one session's alone.
    public var id: Date { date }

    /// A session begun at `date` that played `share` of its reps clean.
    public init(date: Date, share: Double) {
        self.date = date
        self.share = share
    }
}
