import Foundation
import Journal
import Practice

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
    /// nothing. Returns how many items were added. A song named in a goal
    /// or a mark is matched to `songPaths` by name.
    @MainActor
    @discardableResult
    public func takeIn(to journal: Journal, songPaths: [String], at date: Date = .now) throws -> Int
    {
        guard kind == .reply else { throw ReplyFailure.notAReply }
        guard version <= Self.currentVersion else { throw ReplyFailure.newerVersion(version) }
        guard try journal.people().contains(where: { $0.id == personID }) else {
            throw ReplyFailure.unknownPerson
        }
        return try takeInComments(to: journal, at: date)
            + takeInGoals(to: journal, songPaths: songPaths)
            + takeInMarks(to: journal, songPaths: songPaths)
    }

    /// Takes in the comments, one on all the days with those days; returns
    /// how many were new.
    @MainActor
    private func takeInComments(to journal: Journal, at date: Date) throws -> Int {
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
        return added
    }

    /// Takes in the suggested goals, each with its number when it has one;
    /// returns how many were new.
    @MainActor
    private func takeInGoals(to journal: Journal, songPaths: [String]) throws -> Int {
        var added = 0
        for goal in suggestedGoals {
            let record = ReportSuggestion(
                id: goal.id, personID: personID, author: reviewer, kind: .goal)
            record.text = goal.text
            record.day = goal.day
            let target = goal.target.flatMap { target(of: goal.id, $0, songPaths: songPaths) }
            if try journal.receive(record, target: target) { added += 1 }
        }
        return added
    }

    /// Takes in the progress marks on songs found in `songPaths`; returns
    /// how many were new.
    @MainActor
    private func takeInMarks(to journal: Journal, songPaths: [String]) throws -> Int {
        var added = 0
        for mark in marks {
            guard let path = Self.path(of: mark.song, in: songPaths) else { continue }
            let record = ReportSuggestion(
                id: mark.id, personID: personID, author: reviewer, kind: .status)
            record.songPath = path
            record.status = mark.status
            if try journal.receive(record) { added += 1 }
        }
        return added
    }

    /// `target` kept as Today keeps a goal's number, for the suggestion
    /// `id`, on its song as found in `songPaths`; nil for a song not
    /// there, whose goal then comes in words, checked off by hand.
    @MainActor
    private func target(
        of id: UUID, _ target: SuggestedGoal.Target, songPaths: [String]
    ) -> SuggestedGoalTarget? {
        var item: String?
        if let song = target.song {
            guard let path = Self.path(of: song, in: songPaths) else { return nil }
            item = PracticeItem.song(path: path).key
        }
        return SuggestedGoalTarget(
            suggestionID: id, personID: personID, kind: target.kind, value: target.number,
            item: item)
    }

    /// The song called `name` among `songPaths`, by its folder's name.
    private static func path(of name: String, in songPaths: [String]) -> String? {
        songPaths.first { URL(filePath: $0).lastPathComponent == name }
    }
}
