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

    /// Whether it suggests what `other` does: the same goal on the same
    /// day, or the same status of the song the reviewer named alike.
    func says(the other: ReportSuggestion) -> Bool {
        kindValue == other.kindValue && text == other.text && day == other.day
            && songName == other.songName && status == other.status
    }

    /// The song a status is for, by the name the reviewer gave it: its
    /// folder's, which stays as the folder moves, while the path, found
    /// in the library as each reply is taken in, changes with it.
    private var songName: String {
        songPath.isEmpty ? "" : URL(filePath: songPath).lastPathComponent
    }

    /// Takes what `later`, its copy from a reply sent later, says, as
    /// taking in that reply would: edited, it is taken with the answer
    /// given to it; sent again unchanged, the answer here stands, unless
    /// this one still waits and that one was answered. Returns whether
    /// anything changed.
    func takes(_ later: ReportSuggestion) -> Bool {
        guard says(the: later) else {
            offerAgain(as: later)
            answerValue = later.answerValue
            return true
        }
        guard answer == .pending, later.answerValue != answerValue else { return false }
        answerValue = later.answerValue
        return true
    }

    /// Suggests what `edited` does instead, waiting for an answer again.
    func offerAgain(as edited: ReportSuggestion) {
        kindValue = edited.kindValue
        text = edited.text
        day = edited.day
        songPath = edited.songPath
        status = edited.status
        answerValue = Answer.pending.rawValue
    }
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

/// A suggested goal's number, as Today's goals have one: its kind, the
/// number to reach, and the item whose reps count, by key. Kept beside the
/// suggestion by its identity, as a goal's target is beside the goal.
@Model
public final class SuggestedGoalTarget {
    /// The suggestion's identity: a ``ReportSuggestion/id``.
    public var suggestionID = UUID()
    /// Whose journal: a ``Person/id``.
    public var personID = UUID()
    /// The goal's kind, as a ``Goal/Kind`` raw value.
    public var kindValue = Goal.Kind.tempo.rawValue
    /// The number: a tempo, clean runs in a row, or minutes.
    public var value = 0
    /// The item whose reps count, by key; nil for minutes of practice.
    public var item: String?

    /// `value` to reach in a goal of `kind` on `item`, for the suggestion
    /// `suggestionID` in `personID`'s journal.
    public init(suggestionID: UUID, personID: UUID, kind: Goal.Kind, value: Int, item: String?) {
        self.suggestionID = suggestionID
        self.personID = personID
        kindValue = kind.rawValue
        self.value = value
        self.item = item
    }

    /// The goal's kind.
    public var kind: Goal.Kind { Goal.Kind(rawValue: kindValue) ?? .text }
}

/// When the reply a reviewer's comment or suggestion last came in was
/// sent, by the item's identity: a reply sent before it, opened again,
/// changes neither. Kept beside them, as ``ReportCommentPeriod`` is, so
/// adding it changed no earlier model. An item without one came in before
/// it was kept, and its send is unknown: it counts as older than any real
/// one, so the next reply opened stands. When a comment came in says only
/// that its reply was sent by then, and a later reply may have been sent
/// before that, so it decides nothing.
@Model
final class ReplyItemSent {
    /// The comment's or the suggestion's identity.
    var itemID = UUID()
    /// Whose journal: a ``Person/id``.
    var personID = UUID()
    /// When the reviewer sent the reply it last came in.
    var sentAt = Date.distantPast

    init(itemID: UUID, personID: UUID, sentAt: Date) {
        self.itemID = itemID
        self.personID = personID
        self.sentAt = sentAt
    }
}

/// Version 28 adds ``ReplyItemSent``.
public enum JournalSchemaV28: VersionedSchema {
    /// 28.0.0.
    public static let versionIdentifier = Schema.Version(28, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV27.models + [ReplyItemSent.self]
    }
}

/// Version 26 adds ``ReportCommentPeriod`` and ``SuggestedGoalTarget``.
public enum JournalSchemaV26: VersionedSchema {
    /// 26.0.0.
    public static let versionIdentifier = Schema.Version(26, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV25.models + [ReportCommentPeriod.self, SuggestedGoalTarget.self]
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
    /// Adds `comment`, from a reply the reviewer sent at `sentAt`, or
    /// where one with its identity is already there, gives it `comment`'s
    /// text when that reply is the latest it has come in: a reply sent
    /// again after an edit brings the edit, and an earlier one opened
    /// again changes nothing. With `days`, the days of a report it is
    /// about as a whole, when it is on them rather than on one day or
    /// session, unless it has them already: an older version took such a
    /// comment in without them. Returns whether anything was added or
    /// changed.
    @discardableResult
    public func receive(
        _ comment: ReportComment, sentAt: Date, about days: DateInterval? = nil
    ) throws -> Bool {
        try atomically {
            let id = comment.id
            let personID = comment.personID
            // A reply comes from outside: an identity another person's
            // comment has is refused, and their comment left alone.
            guard
                try context.fetchCount(
                    FetchDescriptor<ReportComment>(
                        predicate: #Predicate { $0.id == id && $0.personID != personID })) == 0
            else { return false }
            let kept = try context.fetch(
                FetchDescriptor<ReportComment>(
                    predicate: #Predicate { $0.id == id && $0.personID == personID })
            ).first
            let isLatest = try noteSent(sentAt, of: id, for: personID)
            // A later reply took it back.
            guard kept != nil || isLatest else { return false }
            let isEdited = isLatest && (kept.map { $0.text != comment.text } ?? false)
            if let kept, isEdited { kept.text = comment.text }
            if kept == nil { context.insert(comment) }
            let hasDays =
                try context.fetchCount(
                    FetchDescriptor<ReportCommentPeriod>(
                        predicate: #Predicate { $0.commentID == id && $0.personID == personID }))
                > 0
            let addsDays = days != nil && !hasDays
            if let days, addsDays {
                context.insert(ReportCommentPeriod(commentID: id, personID: personID, days: days))
            }
            let isChanged = kept == nil || isEdited || addsDays
            guard isChanged || isLatest else { return false }
            try commit()
            return isChanged
        }
    }

    /// Notes that the item `itemID` of `personID`'s journal came in a reply
    /// sent at `sentAt`, unless one sent later is noted, and returns
    /// whether that reply is the latest, so what it says stands. An item
    /// kept before sends were noted counts as sent before any reply.
    func noteSent(_ sentAt: Date, of itemID: UUID, for personID: UUID) throws -> Bool {
        let noted = try context.fetch(
            FetchDescriptor<ReplyItemSent>(
                predicate: #Predicate { $0.itemID == itemID && $0.personID == personID })
        ).first
        guard sentAt > noted?.sentAt ?? .distantPast else { return false }
        if let noted {
            noted.sentAt = sentAt
        } else {
            context.insert(ReplyItemSent(itemID: itemID, personID: personID, sentAt: sentAt))
        }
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

    /// Adds `suggestion`, pending, from a reply the reviewer sent at
    /// `sentAt`, or where one with its identity is already there and
    /// `suggestion` says something else, gives it what `suggestion` says
    /// and waits for an answer again, though it had one, when that reply
    /// is the latest it has come in: a reply sent again after an edit
    /// brings the edit, and an earlier one opened again changes nothing.
    /// With `target`, a suggested goal's number, beside it unless it has
    /// one already: an older version took such a goal in without it.
    /// Returns whether anything was added or changed.
    @discardableResult
    public func receive(
        _ suggestion: ReportSuggestion, sentAt: Date, target: SuggestedGoalTarget? = nil
    ) throws -> Bool {
        try atomically {
            let id = suggestion.id
            let personID = suggestion.personID
            // As with a comment: another person's identity is refused.
            guard
                try context.fetchCount(
                    FetchDescriptor<ReportSuggestion>(
                        predicate: #Predicate { $0.id == id && $0.personID != personID })) == 0
            else { return false }
            let kept = try context.fetch(
                FetchDescriptor<ReportSuggestion>(
                    predicate: #Predicate { $0.id == id && $0.personID == personID })
            ).first
            let isLatest = try noteSent(sentAt, of: id, for: personID)
            // A later reply took it back.
            guard kept != nil || isLatest else { return false }
            let isEdited = isLatest && (kept.map { !$0.says(the: suggestion) } ?? false)
            if let kept, isEdited { kept.offerAgain(as: suggestion) }
            if kept == nil { context.insert(suggestion) }
            let hasTarget =
                try context.fetchCount(
                    FetchDescriptor<SuggestedGoalTarget>(
                        predicate: #Predicate { $0.suggestionID == id && $0.personID == personID }))
                > 0
            let addsTarget = target != nil && !hasTarget
            if let target, addsTarget { context.insert(target) }
            let isChanged = kept == nil || isEdited || addsTarget
            guard isChanged || isLatest else { return false }
            try commit()
            return isChanged
        }
    }

    /// Takes back the comment or suggestion `itemID` of `personID`'s
    /// journal, which a reply the reviewer sent at `sentAt` took out, when
    /// that reply is the latest it has come in: a comment goes, and a
    /// suggestion still waiting for an answer; one answered stays as the
    /// person answered it. Another person's item of that identity is
    /// theirs, and stays. Returns whether anything went; nothing goes
    /// unless all of it does.
    @discardableResult
    public func takeBack(_ itemID: UUID, sentAt: Date, for personID: UUID) throws -> Bool {
        try atomically {
            guard try noteSent(sentAt, of: itemID, for: personID) else { return false }
            let tookBack = try removeTakenBack(itemID, for: personID)
            try commit()
            return tookBack
        }
    }

    /// Removes the comment `itemID` of `personID`'s journal, with its
    /// days, or the suggestion while it waits for an answer, with its
    /// number, unsaved: a reply sent later took it back. Returns whether
    /// anything went.
    func removeTakenBack(_ itemID: UUID, for personID: UUID) throws -> Bool {
        let comment = try context.fetch(
            FetchDescriptor<ReportComment>(
                predicate: #Predicate { $0.id == itemID && $0.personID == personID })
        ).first
        let suggestion = try context.fetch(
            FetchDescriptor<ReportSuggestion>(
                predicate: #Predicate { $0.id == itemID && $0.personID == personID })
        ).first
        if let comment {
            context.delete(comment)
            try context.delete(
                model: ReportCommentPeriod.self,
                where: #Predicate { $0.commentID == itemID && $0.personID == personID })
        }
        let waits = suggestion?.answer == .pending
        if let suggestion, waits {
            context.delete(suggestion)
            try context.delete(
                model: SuggestedGoalTarget.self,
                where: #Predicate { $0.suggestionID == itemID && $0.personID == personID })
        }
        return comment != nil || waits
    }

    /// `person`'s comments on a report's days as a whole, with those days,
    /// that are about any day in `interval`, oldest first.
    public func periodComments(
        for person: Person, in interval: DateInterval
    ) throws -> [PeriodComment] {
        let periods = try commentPeriods(for: person)
        return try comments(for: person).compactMap { comment in
            guard let days = periods[comment.id] else { return nil }
            let period = PeriodComment(comment: comment, days: days)
            return period.lastDay >= interval.start && days.start < interval.end ? period : nil
        }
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

    /// Accepts `suggestion` at `date`: a goal is the reviewer's, with its
    /// number when it has one, from that day until the day it is for, or
    /// that day alone once that day has passed; a status becomes the
    /// song's. One a later reply took back since it was read is gone, and
    /// accepting it changes nothing.
    public func accept(
        _ suggestion: ReportSuggestion, for person: Person, at date: Date = .now
    ) throws {
        guard try isKept(suggestion) else { return }
        switch suggestion.kind {
        case .goal:
            let id = suggestion.id
            let target = try context.fetch(
                FetchDescriptor<SuggestedGoalTarget>(
                    predicate: #Predicate { $0.suggestionID == id })
            ).first
            try addGoal(
                suggestion.text, kind: target?.kind ?? .text, target: target?.value,
                item: target?.item, source: .teacher, for: person, on: date, by: suggestion.day)
        case .status:
            if let status = SongProgress.Status(rawValue: suggestion.status) {
                try setStatus(status, of: suggestion.songPath, for: person, at: date)
            }
        }
        suggestion.answerValue = ReportSuggestion.Answer.accepted.rawValue
        try commit()
    }

    /// Declines `suggestion`; it stays recorded as declined. One a later
    /// reply took back since it was read is gone, and declining it
    /// changes nothing.
    public func decline(_ suggestion: ReportSuggestion) throws {
        guard try isKept(suggestion) else { return }
        suggestion.answerValue = ReportSuggestion.Answer.declined.rawValue
        try commit()
    }

    /// Does `work`, all of it or none: a throw part way undoes what it
    /// changed, which the next save would keep otherwise.
    private func atomically<Result>(_ work: () throws -> Result) throws -> Result {
        do {
            return try work()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Whether `suggestion` is still in the journal, as a list read before
    /// a later reply took it back still holds it.
    private func isKept(_ suggestion: ReportSuggestion) throws -> Bool {
        let id = suggestion.id
        return try context.fetchCount(
            FetchDescriptor<ReportSuggestion>(predicate: #Predicate { $0.id == id })) > 0
    }

    /// Removes `person`'s comments and suggestions, with the person.
    func removeReportReplies(of person: Person) throws {
        let id = person.id
        try context.delete(model: ReportComment.self, where: #Predicate { $0.personID == id })
        try context.delete(
            model: ReportCommentPeriod.self, where: #Predicate { $0.personID == id })
        try context.delete(
            model: SuggestedGoalTarget.self, where: #Predicate { $0.personID == id })
        try context.delete(model: ReportSuggestion.self, where: #Predicate { $0.personID == id })
        try context.delete(model: ReplyItemSent.self, where: #Predicate { $0.personID == id })
    }
}
