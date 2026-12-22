import Foundation
import PracticeVocabulary
import SwiftData

/// A reviewer's comment from a report reply: on one session, on a day, or
/// on the report's days as a whole.
@Model
public final class ReportComment {
    #Index<ReportComment>([\.replyItemID])

    /// What a comment is about: exactly one of these.
    public enum Subject: Equatable, Sendable {
        /// The session of this identity, which this journal may not hold.
        case session(UUID)
        /// A day.
        case day(DayNumber)
        /// The report's days as a whole: from the start of its first day
        /// to where its last ends, when the report was made, or as the
        /// next day begins.
        case period(DateInterval)
    }

    /// A comment as a reply brings it in.
    public struct Incoming: Equatable, Sendable {
        /// The reviewer's identity for it, the same in every send.
        public let replyItemID: UUID
        /// Who wrote it.
        public let author: String
        /// What they wrote.
        public let text: String
        /// What it is about.
        public let subject: Subject

        /// `text` by `author` about `subject`, the reply's item
        /// `replyItemID`.
        public init(replyItemID: UUID, author: String, text: String, subject: Subject) {
            self.replyItemID = replyItemID
            self.author = author
            self.text = text
            self.subject = subject
        }
    }

    /// The identity.
    public internal(set) var id = UUID()
    /// Whose journal it is in.
    public internal(set) var person: Person
    /// The reviewer's identity for it, which every send of it carries.
    public internal(set) var replyItemID = UUID()
    /// Who wrote it.
    public internal(set) var author = ""
    /// What they wrote, as the latest send has it.
    public internal(set) var text = ""
    /// When it arrived.
    public internal(set) var receivedAt = Date.now
    /// When the reviewer sent the reply it last came in.
    public internal(set) var sentAt = Date.distantPast
    /// The session it is about, for a comment on one.
    var aboutSessionID: UUID?
    /// The day it is about, as a ``DayNumber`` raw value, for a comment
    /// on a day.
    var dayValue: Int?
    /// Where the days it is about begin, for a comment on them as a whole.
    var periodStart: Date?
    /// Where those days end.
    var periodEnd: Date?

    /// `comment`, in `person`'s journal, from a reply sent at `sentAt`,
    /// arrived at `receivedAt`.
    init(_ comment: Incoming, for person: Person, sentAt: Date, receivedAt: Date) {
        self.person = person
        replyItemID = comment.replyItemID
        author = comment.author
        text = comment.text
        self.sentAt = sentAt
        self.receivedAt = receivedAt
        switch comment.subject {
        case .session(let id): aboutSessionID = id
        case .day(let day): dayValue = day.rawValue
        case .period(let days): (periodStart, periodEnd) = (days.start, days.end)
        }
    }

    /// What it is about. The journal sets exactly one subject's columns.
    public var subject: Subject {
        if let aboutSessionID { return .session(aboutSessionID) }
        if let dayValue { return .day(DayNumber(kept: dayValue)) }
        let start = periodStart ?? receivedAt
        return .period(DateInterval(start: start, end: max(start, periodEnd ?? start)))
    }
}

/// A reviewer's comment on a report's days as a whole, and those days.
public struct PeriodComment {
    /// The comment.
    public let comment: ReportComment
    /// From the start of the first day to where the last ends: when the
    /// report was made, or as the next day begins.
    public let days: DateInterval

    /// A moment in the last day, to name it by.
    var lastDay: Date { max(days.start, days.end.addingTimeInterval(-1)) }

    /// Who wrote it and the days it is about, as `calendar` names them:
    /// "Ms. Lee, Nov 27 – Dec 11", or "Ms. Lee, Dec 1" for one day.
    public func heading(calendar: Calendar = .current) -> String {
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        let first = days.start.formatted(style)
        let last = lastDay.formatted(style)
        return "\(comment.author), " + (first == last ? first : "\(first) – \(last)")
    }
}
