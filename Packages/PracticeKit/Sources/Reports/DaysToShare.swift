import Foundation
import Journal

/// The two reads of the journal the days a report would share are made
/// of, so a test can stand in a journal whose reads fail, as one on a
/// drive that's gone does: a real journal's store can go on reading a
/// file deleted under it, so deleting it fails nothing for sure.
@MainActor
public protocol DaysToShareSource {
    /// The starts of `person`'s lesson days that begin within `interval`
    /// in `calendar`.
    func lessonDays(
        for person: Person, in interval: DateInterval, calendar: Calendar
    ) throws -> Set<Date>
    /// The finished sessions of `person` that count for the days that
    /// begin within `interval` in `calendar`, oldest first.
    func sessions(
        for person: Person, onDaysIn interval: DateInterval, calendar: Calendar
    ) throws -> [PracticeSession]
}

extension Journal: DaysToShareSource {}

/// The days a report would share, read before the person chooses which
/// days' notes to keep private: the last lesson, whether the days hold a
/// session, and each day's notes.
public struct DaysToShare: Equatable, Sendable {
    /// A day's notes, every session's in turn, to choose whether to share.
    public struct DayNotes: Equatable, Sendable {
        /// The day, at its start.
        public let day: Date
        /// Its sessions' notes, in the order they were played.
        public let text: String
    }

    /// The last lesson day, which Since the Last Lesson starts from.
    public let lastLesson: Date?
    /// Whether the days hold a session.
    public let hasSessions: Bool
    /// The days with notes, in order.
    public let notes: [DayNotes]
    /// The days read, from the first's start up to the moment read.
    let interval: DateInterval
    /// When the person's practice history began, said where the days
    /// read start before it: "Your practice history began on Dec 3, 2026,
    /// so the days before it have nothing to share."; nil otherwise.
    public let historyStartSaid: String?

    /// `person`'s `days` as of `now`, read from `journal`: Since the Last
    /// Lesson from the last lesson day read with them.
    @MainActor
    public static func read(
        _ days: ReportDays, for person: Person, from journal: some DaysToShareSource,
        at now: Date,
        calendar: Calendar = .current
    ) throws -> DaysToShare {
        let lastLesson = try journal.lessonDays(
            for: person, in: DateInterval(start: .distantPast, end: now), calendar: calendar
        ).max()
        let resolved: ReportDays =
            if case .sinceLesson = days { .sinceLesson(lastLesson) } else { days }
        let interval = resolved.interval(at: now, calendar: calendar)
        let sessions = try journal.sessions(for: person, onDaysIn: interval, calendar: calendar)
        let byDay = Dictionary(
            grouping: sessions.filter { !$0.note.isEmpty },
            by: { $0.day.start(in: calendar) })
        let began = PracticeReport.historyBegan(
            on: PracticeReport.historyBegan(
                for: person, sessionDays: sessions.map { $0.day.start(in: calendar) },
                in: calendar),
            after: interval.start, in: calendar)
        return DaysToShare(
            lastLesson: lastLesson, hasSessions: !sessions.isEmpty,
            notes: byDay.keys.sorted().map { day in
                DayNotes(
                    day: day,
                    text: (byDay[day] ?? []).sorted { $0.startedAt < $1.startedAt }.map(\.note)
                        .joined(separator: " "))
            }, interval: interval,
            historyStartSaid: began.map {
                "Your practice history began on \($0), so the days before it have nothing to "
                    + "share."
            })
    }
}

/// The days a report would share as the share sheet reads them, each time
/// the person chooses others: being read, read with the takes recorded in
/// them, or unreadable, when nothing is shared until the person can
/// choose which notes to keep private.
public enum DaysRead: Equatable, Sendable {
    /// Until read: the sheet doesn't open saying there's nothing.
    case reading
    /// Read: their notes to choose from, whether there's a session, and
    /// how many takes were recorded in them.
    case read(DaysToShare, takeCount: Int)
    /// They couldn't be read.
    case unreadable

    /// `person`'s `days` as of `now`, read from `journal`, Since the Last
    /// Lesson from the last lesson read with them, and the takes
    /// `countTakes` counts in the days read; unreadable when the journal
    /// can't be read, the days or the takes.
    ///
    /// `countTakes` must count only `person`'s own takes of the library's
    /// songs recorded in those days, as each take is kept for the person
    /// who recorded it: the app's `ReportDraft.takes(of:recordedBy:in:from:)`
    /// reads them so. Nothing here can check it.
    @MainActor
    public static func read(
        _ days: ReportDays, for person: Person, from journal: some DaysToShareSource, at now: Date,
        calendar: Calendar = .current, countingTakes countTakes: (DateInterval) throws -> Int
    ) -> DaysRead {
        do {
            let read = try DaysToShare.read(
                days, for: person, from: journal, at: now, calendar: calendar)
            return .read(read, takeCount: try countTakes(read.interval))
        } catch {
            // Not thrown on: the sheet says the days couldn't be read and
            // offers Try Again, and shares nothing until they are.
            return .unreadable
        }
    }

    /// Why a report of read days would hold nothing.
    public enum NothingToSend: Equatable, Sendable {
        /// The days hold no session and no take.
        case nothingInTheDays
        /// They hold takes alone, and the person left them out.
        case takesLeftOut
    }

    /// Why there's nothing to send, with the takes included or not; nil
    /// when there's something, or the days aren't read.
    public func nothingToSend(includingRecordings: Bool) -> NothingToSend? {
        guard case .read(let days, let takeCount) = self, !days.hasSessions else { return nil }
        if takeCount == 0 { return .nothingInTheDays }
        return includingRecordings ? nil : .takesLeftOut
    }

    /// Whether Share and Save are on, with the takes included or not: once
    /// the days are read, when there is something to send, and never when
    /// they couldn't be read. While they are being read, a frame's work,
    /// they stay on.
    public func canShare(includingRecordings: Bool) -> Bool {
        switch self {
        case .reading: true
        case .read: nothingToSend(includingRecordings: includingRecordings) == nil
        case .unreadable: false
        }
    }
}
