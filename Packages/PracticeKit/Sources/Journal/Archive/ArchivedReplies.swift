import Foundation
import SwiftData

extension JournalArchive {
    /// A reviewer's comment taken in from a reply, with when that reply
    /// was sent.
    public struct ReportCommentRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, author: String, sessionID: UUID?, day: Date?, text: String
        let receivedAt: Date
        /// The days of a report it is about as a whole, when it is on them.
        let days: ReportDays?
        /// When the reply it last came in was sent; nil when it came in
        /// before that was kept.
        let sentAt: Date?
    }

    /// The days of a report a comment is about as a whole: from the start
    /// of the first to where the last ends.
    public struct ReportDays: Codable, Equatable, Sendable {
        let from: Date, to: Date
    }

    /// A reviewer's suggestion taken in from a reply, with the person's
    /// answer and when that reply was sent.
    public struct ReportSuggestionRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, author: String, kind: String, text: String, day: Date?
        let songPath: String, status: String, answer: String
        /// A suggested goal's number, when it has one.
        let target: SuggestedTargetRecord?
        /// When the reply it last came in was sent; nil when it came in
        /// before that was kept.
        let sentAt: Date?
    }

    /// A suggested goal's number: its kind, the number, and the item whose
    /// reps count.
    public struct SuggestedTargetRecord: Codable, Equatable, Sendable {
        let kind: String, value: Int, item: String?
    }

    /// When the reply that took a comment or suggestion back was sent: the
    /// item is no longer kept, and an earlier copy of it stays out.
    public struct ReplySentRecord: Codable, Equatable, Sendable {
        let itemID: UUID, personID: UUID, sentAt: Date
    }
}

/// A person whose journal holds a reply's item, and the item.
private struct ReplyItem: Hashable {
    let id: UUID, personID: UUID
}

extension Journal {
    /// The reviewers' comments and suggestions taken in, each with when its
    /// reply was sent, and when a reply took back an item no longer kept.
    func archiveReplies(into archive: inout JournalArchive) throws {
        var sends = Dictionary(
            try context.fetch(FetchDescriptor<ReplyItemSent>()).map {
                (ReplyItem(id: $0.itemID, personID: $0.personID), $0.sentAt)
            },
            uniquingKeysWith: max)
        let periods = Dictionary(
            try context.fetch(FetchDescriptor<ReportCommentPeriod>()).map {
                (ReplyItem(id: $0.commentID, personID: $0.personID), $0)
            },
            uniquingKeysWith: { first, _ in first })
        archive.reportComments = try context.fetch(FetchDescriptor<ReportComment>()).map {
            let item = ReplyItem(id: $0.id, personID: $0.personID)
            return .init(
                id: $0.id, personID: $0.personID, author: $0.author, sessionID: $0.sessionID,
                day: $0.day, text: $0.text, receivedAt: $0.receivedAt,
                days: periods[item].map { .init(from: $0.from, to: $0.to) },
                sentAt: sends.removeValue(forKey: item))
        }
        let targets = Dictionary(
            try context.fetch(FetchDescriptor<SuggestedGoalTarget>()).map {
                (ReplyItem(id: $0.suggestionID, personID: $0.personID), $0)
            },
            uniquingKeysWith: { first, _ in first })
        archive.reportSuggestions = try context.fetch(FetchDescriptor<ReportSuggestion>()).map {
            let item = ReplyItem(id: $0.id, personID: $0.personID)
            return .init(
                id: $0.id, personID: $0.personID, author: $0.author, kind: $0.kindValue,
                text: $0.text, day: $0.day, songPath: $0.songPath, status: $0.status,
                answer: $0.answerValue,
                target: targets[item].map {
                    .init(kind: $0.kindValue, value: $0.value, item: $0.item)
                },
                sentAt: sends.removeValue(forKey: item))
        }
        archive.repliesTakenBack = sends.map {
            .init(itemID: $0.key.id, personID: $0.key.personID, sentAt: $0.value)
        }
    }

    /// Adds the reviewers' comments and suggestions the journal doesn't
    /// have, each noted as sent when its reply was, and notes when a reply
    /// took back an item no longer kept. Returns how many were added.
    func restoreReplies(_ archive: JournalArchive) throws -> Int {
        let comments = Set(
            try context.fetch(FetchDescriptor<ReportComment>()).map(\.id))
        let suggestions = Set(
            try context.fetch(FetchDescriptor<ReportSuggestion>()).map(\.id))
        var added = 0
        for record in archive.reportComments where !comments.contains(record.id) {
            context.insert(record.comment)
            if let days = record.days {
                context.insert(
                    ReportCommentPeriod(
                        commentID: record.id, personID: record.personID,
                        days: DateInterval(start: days.from, end: max(days.from, days.to))))
            }
            if let sentAt = record.sentAt {
                _ = try noteSent(sentAt, of: record.id, for: record.personID)
            }
            added += 1
        }
        for record in archive.reportSuggestions where !suggestions.contains(record.id) {
            context.insert(record.suggestion)
            if let target = record.target {
                context.insert(
                    SuggestedGoalTarget(
                        suggestionID: record.id, personID: record.personID,
                        kind: Goal.Kind(rawValue: target.kind) ?? .text, value: target.value,
                        item: target.item))
            }
            if let sentAt = record.sentAt {
                _ = try noteSent(sentAt, of: record.id, for: record.personID)
            }
            added += 1
        }
        for record in archive.repliesTakenBack
        where try noteSent(record.sentAt, of: record.itemID, for: record.personID) {
            added += 1
        }
        return added
    }
}

extension JournalArchive.ReportCommentRecord {
    /// The comment, as it was taken in.
    fileprivate var comment: ReportComment {
        let comment = ReportComment(
            id: id, personID: personID, author: author, text: text, receivedAt: receivedAt)
        comment.sessionID = sessionID
        comment.day = day
        return comment
    }
}

extension JournalArchive.ReportSuggestionRecord {
    /// The suggestion, as it was taken in and answered.
    fileprivate var suggestion: ReportSuggestion {
        let suggestion = ReportSuggestion(
            id: id, personID: personID, author: author, kind: .goal)
        suggestion.kindValue = kind
        suggestion.text = text
        suggestion.day = day
        suggestion.songPath = songPath
        suggestion.status = status
        suggestion.answerValue = answer
        return suggestion
    }
}
