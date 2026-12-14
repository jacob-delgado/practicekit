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

    /// Takes the reviewers' comments and suggestions in from `archive` as
    /// a reply brings them: of an item both have, the later copy stands,
    /// the one from the reply sent later, so a backup brings an edit and
    /// a take-back made after the journal's copy, and never brings back
    /// what a later reply took out here; of the same reply's, an answer
    /// stands over one still waiting. Returns how many records were taken
    /// in, and how many items here a take-back removed.
    func restoreReplies(_ archive: JournalArchive) throws -> Restored {
        let sends = Dictionary(
            try context.fetch(FetchDescriptor<ReplyItemSent>()).map {
                (ReplyItem(id: $0.itemID, personID: $0.personID), $0.sentAt)
            },
            uniquingKeysWith: max)
        let comments = Dictionary(
            try context.fetch(FetchDescriptor<ReportComment>()).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first })
        let suggestions = Dictionary(
            try context.fetch(FetchDescriptor<ReportSuggestion>()).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first })
        var restored = 0
        for record in archive.reportComments {
            let item = ReplyItem(id: record.id, personID: record.personID)
            let kept = comments[record.id]
            if try restore(record, over: kept, sentHere: sends[item]) { restored += 1 }
        }
        for record in archive.reportSuggestions {
            let item = ReplyItem(id: record.id, personID: record.personID)
            let kept = suggestions[record.id]
            if try restore(record, over: kept, sentHere: sends[item]) { restored += 1 }
        }
        var takenBack = 0
        for record in archive.repliesTakenBack {
            // The take-back's send, noted, is a record restored; the item
            // it removes here is said apart, as gone.
            guard try noteSent(record.sentAt, of: record.itemID, for: record.personID) else {
                continue
            }
            restored += 1
            if try removeTakenBack(record.itemID, for: record.personID) { takenBack += 1 }
        }
        return Restored(records: restored, takenBack: takenBack)
    }

    /// Whether `sentAt`, when the reply a backup's copy of the item `item`
    /// came in was sent, is later than the copy here, `isKept` or not,
    /// whose reply was sent at `sentHere`; it is noted as the item's send
    /// when it is. A copy from before sends were kept is the earlier of
    /// two, though one with no send here stands where nothing else does.
    private func isLater(
        _ sentAt: Date?, of item: ReplyItem, isKept: Bool, sentHere: Date?
    ) throws -> Bool {
        guard let sentAt else { return !isKept && sentHere == nil }
        return try noteSent(sentAt, of: item.id, for: item.personID)
    }

    /// Takes in a backup's `record` of a comment, over the one `kept`
    /// here, if any, whose reply was sent at `sentHere`. Returns whether
    /// anything changed.
    private func restore(
        _ record: JournalArchive.ReportCommentRecord, over kept: ReportComment?, sentHere: Date?
    ) throws -> Bool {
        // Another person's comment has the identity: theirs, left alone.
        if let kept, kept.personID != record.personID { return false }
        let item = ReplyItem(id: record.id, personID: record.personID)
        var isChanged = false
        if try isLater(record.sentAt, of: item, isKept: kept != nil, sentHere: sentHere) {
            if let kept {
                isChanged = kept.text != record.text
                kept.text = record.text
            } else {
                context.insert(record.comment)
                isChanged = true
            }
        } else if kept == nil {
            return false
        }
        return try addDays(of: record) || isChanged
    }

    /// Adds the days `record`'s comment is about, unless it has them.
    private func addDays(of record: JournalArchive.ReportCommentRecord) throws -> Bool {
        let (id, personID) = (record.id, record.personID)
        guard let days = record.days,
            try context.fetchCount(
                FetchDescriptor<ReportCommentPeriod>(
                    predicate: #Predicate { $0.commentID == id && $0.personID == personID })) == 0
        else { return false }
        context.insert(
            ReportCommentPeriod(
                commentID: id, personID: personID,
                days: DateInterval(start: days.from, end: max(days.from, days.to))))
        return true
    }

    /// Takes in a backup's `record` of a suggestion, over the one `kept`
    /// here, if any, whose reply was sent at `sentHere`: the later copy
    /// with its answer, or the answer to the same reply's copy waiting
    /// here. Returns whether anything changed.
    private func restore(
        _ record: JournalArchive.ReportSuggestionRecord, over kept: ReportSuggestion?,
        sentHere: Date?
    ) throws -> Bool {
        if let kept, kept.personID != record.personID { return false }
        let item = ReplyItem(id: record.id, personID: record.personID)
        var isChanged = false
        if try isLater(record.sentAt, of: item, isKept: kept != nil, sentHere: sentHere) {
            if let kept {
                isChanged = kept.takes(record.suggestion)
            } else {
                context.insert(record.suggestion)
                isChanged = true
            }
        } else if let kept, sentHere == record.sentAt, kept.answer == .pending {
            kept.answerValue = record.answer
            isChanged = kept.answer != .pending
        } else if kept == nil {
            return false
        }
        return try addTarget(of: record) || isChanged
    }

    /// Adds `record`'s suggested goal's number, unless it has one.
    private func addTarget(of record: JournalArchive.ReportSuggestionRecord) throws -> Bool {
        let (id, personID) = (record.id, record.personID)
        guard let target = record.target,
            try context.fetchCount(
                FetchDescriptor<SuggestedGoalTarget>(
                    predicate: #Predicate { $0.suggestionID == id && $0.personID == personID }))
                == 0
        else { return false }
        context.insert(
            SuggestedGoalTarget(
                suggestionID: id, personID: personID,
                kind: Goal.Kind(rawValue: target.kind) ?? .text, value: target.value,
                item: target.item))
        return true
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
