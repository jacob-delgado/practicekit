import Foundation
import SwiftData

/// A reviewer's comment from a report reply, on a day or on one session.
@Model
public final class ReportComment {
    /// The identity, from the reply, so importing it twice keeps one.
    public var id = UUID()
    /// Whose journal it is in: a ``Person/id``.
    public var personID = UUID()
    /// Who wrote it.
    public var author = ""
    /// The session it is about, if it is about one.
    public var sessionID: UUID?
    /// The day it is about, if it is about a day.
    public var day: Date?
    /// What they wrote.
    public var text = ""
    /// When it arrived.
    public var receivedAt = Date.now

    /// A comment by `author` for `personID`.
    public init(id: UUID, personID: UUID, author: String, text: String, receivedAt: Date) {
        self.id = id
        self.personID = personID
        self.author = author
        self.text = text
        self.receivedAt = receivedAt
    }
}

/// Something a reviewer suggested, waiting for the person to accept or
/// decline it: a goal for a day, or a song's new status.
@Model
public final class ReportSuggestion {
    /// What is suggested.
    public enum Kind: String, Sendable {
        /// A goal: `text` on `day`.
        case goal
        /// A song's status: `songPath` to `status`.
        case status
    }

    /// Where the person stands on it.
    public enum Answer: String, Sendable {
        case pending, accepted, declined
    }

    /// The identity, from the reply.
    public var id = UUID()
    /// Whose journal: a ``Person/id``.
    public var personID = UUID()
    /// Who suggested it.
    public var author = ""
    /// A ``Kind`` raw value.
    public var kindValue = Kind.goal.rawValue
    /// The goal's text.
    public var text = ""
    /// The goal's day.
    public var day: Date?
    /// The song, for a status.
    public var songPath = ""
    /// The suggested status, as a ``SongProgress/Status`` raw value.
    public var status = ""
    /// An ``Answer`` raw value.
    public var answerValue = Answer.pending.rawValue

    /// A suggestion of `kind` by `author` for `personID`.
    public init(id: UUID, personID: UUID, author: String, kind: Kind) {
        self.id = id
        self.personID = personID
        self.author = author
        kindValue = kind.rawValue
    }

    /// What is suggested.
    public var kind: Kind { Kind(rawValue: kindValue) ?? .goal }
    /// Where the person stands on it.
    public var answer: Answer { Answer(rawValue: answerValue) ?? .pending }
}

/// The days a reviewer's comment on a report's days as a whole is about.
/// Kept beside the comment by its identity, so adding it changed no
/// earlier model and older journals migrate as they are.
@Model
public final class ReportCommentPeriod {
    /// The comment's identity: a ``ReportComment/id``.
    public var commentID = UUID()
    /// Whose journal: a ``Person/id``.
    public var personID = UUID()
    /// The start of the report's first day.
    public var from = Date.distantPast
    /// Where its last day ends: now, as it was made, or as the next day
    /// begins.
    public var to = Date.distantPast

    /// `days`, the comment `commentID` is about, in `personID`'s journal.
    public init(commentID: UUID, personID: UUID, days: DateInterval) {
        self.commentID = commentID
        self.personID = personID
        from = days.start
        to = days.end
    }
}

/// Version 26 adds ``ReportCommentPeriod``.
public enum JournalSchemaV26: VersionedSchema {
    /// 26.0.0.
    public static let versionIdentifier = Schema.Version(26, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV25.models + [ReportCommentPeriod.self]
    }
}

/// Version 7 adds ``ReportComment`` and ``ReportSuggestion``.
public enum JournalSchemaV7: VersionedSchema {
    /// 7.0.0.
    public static let versionIdentifier = Schema.Version(7, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV6.models + [ReportComment.self, ReportSuggestion.self]
    }
}

extension Journal {
    /// Adds `comment` unless one with its identity is already there, with
    /// `days`, the days of a report it is about as a whole, when it is on
    /// them rather than on one day or session. Returns whether it was
    /// added.
    @discardableResult
    public func receive(_ comment: ReportComment, about days: DateInterval? = nil) throws -> Bool {
        let id = comment.id
        guard
            try context.fetchCount(
                FetchDescriptor<ReportComment>(predicate: #Predicate { $0.id == id })) == 0
        else { return false }
        context.insert(comment)
        if let days {
            context.insert(
                ReportCommentPeriod(commentID: id, personID: comment.personID, days: days))
        }
        try commit()
        return true
    }

    /// The days each of `person`'s comments on a report's days as a whole
    /// is about, by the comment's identity.
    public func commentPeriods(for person: Person) throws -> [UUID: DateInterval] {
        let id = person.id
        return try context.fetch(
            FetchDescriptor<ReportCommentPeriod>(predicate: #Predicate { $0.personID == id })
        )
        .reduce(into: [:]) { periods, period in
            periods[period.commentID] = DateInterval(
                start: period.from, end: max(period.from, period.to))
        }
    }

    /// Adds `suggestion`, pending, unless one with its identity is there.
    @discardableResult
    public func receive(_ suggestion: ReportSuggestion) throws -> Bool {
        let id = suggestion.id
        guard
            try context.fetchCount(
                FetchDescriptor<ReportSuggestion>(predicate: #Predicate { $0.id == id }))
                == 0
        else { return false }
        context.insert(suggestion)
        try commit()
        return true
    }

    /// `person`'s comments from reviewers, oldest first.
    public func comments(for person: Person) throws -> [ReportComment] {
        let id = person.id
        return try context.fetch(
            FetchDescriptor<ReportComment>(
                predicate: #Predicate { $0.personID == id }, sortBy: [SortDescriptor(\.receivedAt)])
        )
    }

    /// `person`'s suggestions still waiting for an answer.
    public func pendingSuggestions(for person: Person) throws -> [ReportSuggestion] {
        let id = person.id
        let pending = ReportSuggestion.Answer.pending.rawValue
        return try context.fetch(
            FetchDescriptor<ReportSuggestion>(
                predicate: #Predicate { $0.personID == id && $0.answerValue == pending }))
    }

    /// Accepts `suggestion`: a goal joins its day as the reviewer's, a status
    /// becomes the song's.
    public func accept(
        _ suggestion: ReportSuggestion, for person: Person, at date: Date = .now
    ) throws {
        switch suggestion.kind {
        case .goal:
            try addGoal(
                suggestion.text, kind: .text, source: .teacher, for: person,
                on: suggestion.day ?? date)
        case .status:
            if let status = SongProgress.Status(rawValue: suggestion.status) {
                try setStatus(status, of: suggestion.songPath, for: person, at: date)
            }
        }
        suggestion.answerValue = ReportSuggestion.Answer.accepted.rawValue
        try commit()
    }

    /// Declines `suggestion`; it stays recorded as declined.
    public func decline(_ suggestion: ReportSuggestion) throws {
        suggestion.answerValue = ReportSuggestion.Answer.declined.rawValue
        try commit()
    }

    /// Removes `person`'s comments and suggestions, with the person.
    func removeReportReplies(of person: Person) throws {
        let id = person.id
        try context.delete(model: ReportComment.self, where: #Predicate { $0.personID == id })
        try context.delete(
            model: ReportCommentPeriod.self, where: #Predicate { $0.personID == id })
        try context.delete(model: ReportSuggestion.self, where: #Predicate { $0.personID == id })
    }
}
