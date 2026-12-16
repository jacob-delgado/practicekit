import Foundation
import Journal
import Practice
import PracticeVocabulary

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

    /// What taking in a reply did: what it brought, and what it took back.
    public struct TakenIn: Equatable, Sendable {
        /// Comments, goals and marks new, or edited since an earlier send.
        public var brought: Int
        /// What the reviewer took out since an earlier send, gone now.
        public var takenBack: Int

        /// A reply that brought `brought` and took back `takenBack`.
        public init(brought: Int, takenBack: Int) {
            self.brought = brought
            self.takenBack = takenBack
        }

        /// A reply that changed nothing: taken in already, or every item
        /// in it replaced by a later reply.
        public static let nothing = TakenIn(brought: 0, takenBack: 0)
    }

    /// Takes in this reply: its comments go into the person's journal and its
    /// goals and marks wait there for the person to accept or decline.
    /// Anything already taken in is skipped, so importing twice adds
    /// nothing, unless this reply was sent after the one it came in and
    /// the reviewer has edited it since, when the edit replaces it, or
    /// taken it out, when it goes: a reply sent earlier, opened again,
    /// changes nothing. Returns how many items it brought and took back.
    /// A song
    /// named in a goal or a mark is the one of the library's `songs`, each
    /// with its title, that the report's sessions played by that title, as
    /// two songs can share one, else the first so titled.
    @MainActor
    @discardableResult
    public func takeIn(
        to journal: Journal, songs library: [(id: SongID, title: String)], at date: Date = .now
    ) throws -> TakenIn {
        guard kind == .reply else { throw ReplyFailure.notAReply }
        guard version <= Self.currentVersion else { throw ReplyFailure.newerVersion(version) }
        guard let person = try journal.people().first(where: { $0.id == personID }) else {
            throw ReplyFailure.unknownPerson
        }
        let songs = SongsByName(
            practiced: try journal.sessions(
                for: person, in: DateInterval(start: from, end: max(from, to))
            ).reversed().compactMap(\.songID),
            inLibrary: library)
        let brought =
            try takeInComments(to: journal, at: date)
            + takeInGoals(to: journal, songs: songs)
            + takeInMarks(to: journal, songs: songs)
        return TakenIn(brought: brought, takenBack: try takeBack(from: journal))
    }

    /// Takes back what the reviewer took out of the reply since an
    /// earlier send; returns how many were there to take back.
    @MainActor
    private func takeBack(from journal: Journal) throws -> Int {
        try takenBack.filter { try journal.takeBack($0, sentAt: createdAt, for: personID) }.count
    }

    /// Takes in the comments, one on all the days with those days; returns
    /// how many were new or edited.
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
            if try journal.receive(record, sentAt: createdAt, about: days) { added += 1 }
        }
        return added
    }

    /// Takes in the suggested goals, each with its number when it has one;
    /// returns how many were new or edited.
    @MainActor
    private func takeInGoals(to journal: Journal, songs: SongsByName) throws -> Int {
        var added = 0
        for goal in suggestedGoals {
            let record = ReportSuggestion(
                id: goal.id, personID: personID, author: reviewer, kind: .goal)
            record.text = goal.text
            record.day = goal.day
            let target = goal.target.flatMap { target(of: goal.id, $0, songs: songs) }
            if try journal.receive(record, sentAt: createdAt, target: target) { added += 1 }
        }
        return added
    }

    /// Takes in the progress marks on songs found in `songs`; returns how
    /// many were new or changed.
    @MainActor
    private func takeInMarks(to journal: Journal, songs: SongsByName) throws -> Int {
        var added = 0
        for mark in marks {
            guard let song = songs.song(titled: mark.song) else { continue }
            let record = ReportSuggestion(
                id: mark.id, personID: personID, author: reviewer, kind: .status)
            record.song = song
            record.status = mark.status
            if try journal.receive(record, sentAt: createdAt) { added += 1 }
        }
        return added
    }

    /// `target` kept as Today keeps a goal's number, for the suggestion
    /// `id`, on its song as found in `songs`, or that song's part; nil for
    /// a song not there, whose goal then comes in words, checked off by
    /// hand.
    @MainActor
    private func target(
        of id: UUID, _ target: SuggestedGoal.Target, songs: SongsByName
    ) -> SuggestedGoalTarget? {
        var item: String?
        if let song = target.song {
            guard let found = songs.song(titled: song) else { return nil }
            item =
                target.part.map { PracticeItem.section(id: $0.id).key }
                ?? PracticeItem.song(found).key
        }
        return SuggestedGoalTarget(
            suggestionID: id, personID: personID, kind: target.kind, value: target.number,
            item: item)
    }
}

/// The library's songs a reply names, by their titles: a report names a
/// song so, and two can share one ("Basket Case" by Green Day, and the
/// person's own cover).
private struct SongsByName {
    /// The songs the report's sessions played, the latest first.
    let practiced: [SongID]
    /// The library's songs, each with its title, in the library's order.
    let inLibrary: [(id: SongID, title: String)]

    /// The song titled `title`: the latest the report's sessions played,
    /// which the reviewer read, when the library has it still; else the
    /// first of the library's.
    func song(titled title: String) -> SongID? {
        let titled = Set(inLibrary.filter { $0.title == title }.map(\.id))
        return practiced.first(where: titled.contains)
            ?? inLibrary.first { $0.title == title }?.id
    }
}
