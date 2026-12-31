import Foundation
import Journal
import Practice
import PracticeVocabulary

/// What Progress shows of a range's sessions (docs/design.md,
/// *Progress*), gathered as the journal's long read hands over each
/// slice (`Journal.readSliceBySlice`), so no session is kept past its
/// slice.
/// Only the sessions on the range's days count, its steps on time too,
/// each on the day it began where it began.
@MainActor
public struct RangeFigures {
    /// The range's days, up to the moment read.
    public let span: DateInterval
    /// The calendar its days are counted by.
    public let calendar: Calendar
    /// The days that begin within `span`, as the journal keeps them.
    private let dayValues: Range<Int>
    /// How many sessions the range's days hold.
    public private(set) var count = 0
    /// Each rated session's day and feeling.
    public private(set) var feelings: [(day: DayNumber, feeling: PracticeSession.Feeling)] = []
    /// Each session's share of reps played clean, cold runs aside.
    public private(set) var clean: [SessionClean] = []
    /// Each day's seconds practiced and minutes planned in sessions.
    public private(set) var days: [DayNumber: (seconds: Double, plannedMinutes: Int)] = [:]
    /// The reps read against their items, cold runs aside, by item:
    /// nil's those of none (a plain loop).
    public private(set) var itemReps: [PracticeItem?: [BestTimes.Rep]] = [:]
    /// Every rep, for what we noticed.
    public private(set) var reps: [Noticed.Rep] = []
    /// Each step paced as its session ended.
    public private(set) var paced: [PacedStep] = []

    /// No sessions yet, of the range `span`, its days counted by
    /// `calendar`.
    public init(span: DateInterval, calendar: Calendar) {
        self.span = span
        self.calendar = calendar
        dayValues = DayNumber.rawValues(beginningIn: span, in: calendar)
    }

    /// Adds what Progress shows of each of `sessions` on the range's days,
    /// `journal` reading its reps against their items.
    public mutating func add(_ sessions: [PracticeSession], from journal: Journal) {
        for session in sessions where dayValues.contains(session.day.rawValue) {
            add(session, from: journal)
        }
    }

    private mutating func add(_ session: PracticeSession, from journal: Journal) {
        count += 1
        paced += session.pacedSteps
        let day = session.day
        if let feeling = session.feeling { feelings.append((day, feeling)) }
        days[day, default: (0, 0)].seconds += session.practicedSeconds ?? 0
        days[day, default: (0, 0)].plannedMinutes += session.plannedMinutes
        addReps(of: session, from: journal)
    }

    /// Adds `session`'s reps, each read from the journal once, in one pass
    /// over its stretches: every rep for what we noticed, and the warm
    /// ones to its share clean and to what they worked on. A rep's fields
    /// are model reads, which All makes for a decade of reps.
    private mutating func addReps(of session: PracticeSession, from journal: Journal) {
        var warm = 0
        var warmClean = 0
        for stretch in journal.stretches(in: [session]) {
            let counts = stretch.countTowardAnItem
            var stretchesReps: [BestTimes.Rep] = []
            for rep in stretch.reps {
                let at = rep.playedAt
                let isClean = rep.isClean
                let isColdRun = rep.isColdRun
                reps.append(
                    Noticed.Rep(at: at, day: session.day, isClean: isClean, isColdRun: isColdRun))
                guard !isColdRun else { continue }
                warm += 1
                if isClean { warmClean += 1 }
                if counts { stretchesReps.append(BestTimes.Rep(at: at, isClean: isClean)) }
            }
            // By item once a stretch, never a rep.
            if !stretchesReps.isEmpty {
                itemReps[stretch.item, default: []].append(contentsOf: stretchesReps)
            }
        }
        guard warm > 0 else { return }
        clean.append(
            SessionClean(date: session.startedAt, share: Double(warmClean) / Double(warm)))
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
