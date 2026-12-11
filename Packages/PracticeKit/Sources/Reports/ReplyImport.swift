import Foundation
import Journal

extension PracticeReport {
    /// Why a reply could not be taken in.
    public enum ReplyFailure: Error, Equatable {
        /// The file is a report, not a reply.
        case notAReply
        /// It is for someone not in this journal.
        case unknownPerson
        /// A newer PracticeKit made it.
        case newerVersion(Int)
    }

    /// Takes in this reply: its comments go into the person's journal and its
    /// goals and marks wait there for the person to accept or decline.
    /// Anything already taken in is skipped, so importing twice adds
    /// nothing. Returns how many items were added. A song named in a mark is
    /// matched to `songPaths` by name.
    @MainActor
    @discardableResult
    public func takeIn(to journal: Journal, songPaths: [String], at date: Date = .now) throws -> Int
    {
        guard kind == .reply else { throw ReplyFailure.notAReply }
        guard version <= Self.currentVersion else { throw ReplyFailure.newerVersion(version) }
        guard try journal.people().contains(where: { $0.id == personID }) else {
            throw ReplyFailure.unknownPerson
        }
        var added = 0
        for comment in comments {
            let record = ReportComment(
                id: comment.id, personID: personID, author: reviewer, text: comment.text,
                receivedAt: date)
            record.sessionID = comment.sessionID
            record.day = comment.day
            let days = comment.isOnAllTheDays ? DateInterval(start: from, end: max(from, to)) : nil
            if try journal.receive(record, about: days) { added += 1 }
        }
        for goal in suggestedGoals {
            let record = ReportSuggestion(
                id: goal.id, personID: personID, author: reviewer, kind: .goal)
            record.text = goal.text
            record.day = goal.day
            if try journal.receive(record) { added += 1 }
        }
        for mark in marks {
            guard
                let path = songPaths.first(where: {
                    URL(filePath: $0).lastPathComponent == mark.song
                })
            else {
                continue
            }
            let record = ReportSuggestion(
                id: mark.id, personID: personID, author: reviewer, kind: .status)
            record.songPath = path
            record.status = mark.status
            if try journal.receive(record) { added += 1 }
        }
        return added
    }
}
