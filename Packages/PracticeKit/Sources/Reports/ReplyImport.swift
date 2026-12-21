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
            inLibrary: library,
            tempos: try journal.songs(withIDs: Set(library.map(\.id))).mapValues(\.tempo))
        let brought =
            try takeInComments(to: journal, for: person, at: date)
            + takeInGoals(to: journal, for: person, songs: songs)
            + takeInMarks(to: journal, for: person, songs: songs)
        return TakenIn(brought: brought, takenBack: try takeBack(from: journal, for: person))
    }

    /// Takes back what the reviewer took out of the reply since an
    /// earlier send; returns how many were there to take back.
    @MainActor
    private func takeBack(from journal: Journal, for person: Person) throws -> Int {
        try takenBack.filter { try journal.takeBack($0, sentAt: createdAt, for: person) }.count
    }

    /// Takes in the comments, each about its session, its day, or all the
    /// report's days; returns how many were new or edited.
    @MainActor
    private func takeInComments(
        to journal: Journal, for person: Person, at date: Date
    ) throws -> Int {
        try comments.filter { comment in
            try journal.receive(
                ReportComment.Incoming(
                    replyItemID: comment.id, author: reviewer, text: comment.text,
                    subject: subject(of: comment)),
                for: person, sentAt: createdAt, at: date)
        }.count
    }

    /// What `comment` is about: its session, its day in the report's
    /// calendar, or with neither, the report's days.
    private func subject(of comment: Comment) -> ReportComment.Subject {
        if let session = comment.sessionID { return .session(session) }
        if let day = comment.day { return .day(DayNumber(day, in: calendar)) }
        return .period(DateInterval(start: from, end: max(from, to)))
    }

    /// Takes in the suggested goals, each with its number when it has one;
    /// returns how many were new or edited.
    @MainActor
    private func takeInGoals(
        to journal: Journal, for person: Person, songs: SongsByName
    ) throws -> Int {
        try suggestedGoals.filter { goal in
            try journal.receive(
                ReportSuggestion.Incoming(
                    replyItemID: goal.id, author: reviewer,
                    proposal: proposal(of: goal, songs: songs)),
                for: person, sentAt: createdAt)
        }.count
    }

    /// Takes in the progress marks on songs found in `songs`; returns how
    /// many were new or changed. A mark of a status this version doesn't
    /// know is skipped.
    @MainActor
    private func takeInMarks(
        to journal: Journal, for person: Person, songs: SongsByName
    ) throws -> Int {
        try marks.filter { mark in
            guard let song = songs.song(titled: mark.song),
                let status = SongProgress.Status(rawValue: mark.status)
            else { return false }
            return try journal.receive(
                ReportSuggestion.Incoming(
                    replyItemID: mark.id, author: reviewer, proposal: .status(status, of: song)),
                for: person, sentAt: createdAt)
        }.count
    }

    /// `goal` as Today keeps one: its number, when it has one, with the
    /// item whose reps count, its song as found in `songs`, or that song's
    /// part; in the reviewer's words alone for a song not there, checked
    /// off by hand.
    private func proposal(
        of goal: SuggestedGoal, songs: SongsByName
    ) -> ReportSuggestion.Proposal {
        .goal(
            aim(of: goal, songs: songs) ?? .words(goal.text),
            dueBy: DayNumber(goal.day, in: calendar))
    }

    /// What `goal`'s number aims at, on its song as found in `songs` or
    /// that song's part, a tempo as a share of the song's full speed now;
    /// nil for a goal in words, on a song not there, or a tempo on a song
    /// with none.
    private func aim(of goal: SuggestedGoal, songs: SongsByName) -> Goal.Aim? {
        switch goal.target {
        case nil: return nil
        case .minutes(let minutes): return .minutes(minutes)
        case .tempo(let song, let bpm, let part):
            guard let found = songs.song(titled: song),
                let speed = songs.tempos[found]?.speed(ofBPM: Double(bpm))
            else { return nil }
            return item(song: song, part: part, in: songs).map { .tempo(.speed(speed), on: $0) }
        case .cleanStreak(let song, let count, let part):
            return item(song: song, part: part, in: songs).map { .streak(count: count, on: $0) }
        }
    }

    /// The song titled `song` as found in `songs`, or its `part`; nil for a
    /// song not there.
    private func item(
        song: String, part: PracticeReport.Part?, in songs: SongsByName
    ) -> PracticeItem? {
        songs.song(titled: song).map { found in part.map { .section(id: $0.id) } ?? .song(found) }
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
    /// Each of their tempos, as the journal keeps it.
    let tempos: [SongID: SongTempo]

    /// The song titled `title`: the latest the report's sessions played,
    /// which the reviewer read, when the library has it still; else the
    /// first of the library's.
    func song(titled title: String) -> SongID? {
        let titled = Set(inLibrary.filter { $0.title == title }.map(\.id))
        return practiced.first(where: titled.contains)
            ?? inLibrary.first { $0.title == title }?.id
    }
}
