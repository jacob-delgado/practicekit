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

    /// Takes in this reply, all of it or none: its comments go into the
    /// person's journal and its goals and marks wait there for the person
    /// to accept or decline.
    /// Anything already taken in is skipped, so importing twice adds
    /// nothing, unless this reply was sent after the one it came in and
    /// the reviewer has edited it since, when the edit replaces it, or
    /// taken it out, when it goes: a reply sent earlier, opened again,
    /// changes nothing. Returns how many items it brought and took back.
    /// A song named in a goal or a mark is the one of the library's
    /// `songs`, each with its title, that the report's sessions played by
    /// that title, as two songs can share one, else the first so titled.
    @MainActor
    @discardableResult
    public func takeIn(
        to journal: Journal, songs library: [(id: SongID, title: String)], at date: Date = .now
    ) throws -> IncomingReply.TakenIn {
        guard kind == .reply else { throw ReplyFailure.notAReply }
        guard version <= Self.currentVersion else { throw ReplyFailure.newerVersion(version) }
        guard let person = try journal.people().first(where: { $0.id == personID }) else {
            throw ReplyFailure.unknownPerson
        }
        let songs = try songsByName(in: journal, for: person, library: library)
        return try journal.receive(
            IncomingReply(
                sentAt: createdAt,
                comments: comments.map(incoming),
                suggestions: suggestedGoals.map { incoming($0, songs: songs) }
                    + marks.compactMap { incoming($0, songs: songs) },
                takenBack: takenBack),
            for: person, at: date)
    }

    /// The library's songs as the reply names them, with what the journal
    /// keeps of each: its tempo, and the parts the reply's goals name.
    @MainActor
    private func songsByName(
        in journal: Journal, for person: Person, library: [(id: SongID, title: String)]
    ) throws -> SongsByName {
        let parts = Set(suggestedGoals.compactMap(\.target?.part?.id))
        return SongsByName(
            practiced: try journal.sessions(
                for: person, in: DateInterval(start: from, end: max(from, to))
            ).reversed().compactMap(\.songID),
            inLibrary: library,
            tempos: try journal.songs(withIDs: Set(library.map(\.id))).mapValues(\.tempo),
            parts: try journal.sections(withIDs: parts).mapValues(\.song))
    }

    /// `comment` as the journal takes it in.
    private func incoming(_ comment: Comment) -> ReportComment.Incoming {
        ReportComment.Incoming(
            replyItemID: comment.id, author: reviewer, text: comment.text,
            subject: subject(of: comment))
    }

    /// What `comment` is about: its session, its day in the report's
    /// calendar, or with neither, the report's days.
    private func subject(of comment: Comment) -> ReportComment.Subject {
        if let session = comment.sessionID { return .session(session) }
        if let day = comment.day { return .day(DayNumber(day, in: calendar)) }
        return .period(DateInterval(start: from, end: max(from, to)))
    }

    /// `goal` as the journal takes it in, with its number when it has one.
    private func incoming(
        _ goal: SuggestedGoal, songs: SongsByName
    ) -> ReportSuggestion.Incoming {
        ReportSuggestion.Incoming(
            replyItemID: goal.id, author: reviewer, proposal: proposal(of: goal, songs: songs))
    }

    /// `mark` as the journal takes it in; nil for a mark on a song not in
    /// `songs`, or of a status this version doesn't know.
    private func incoming(_ mark: SongStatus, songs: SongsByName) -> ReportSuggestion.Incoming? {
        guard let song = songs.song(titled: mark.song),
            let status = SongProgress.Status(rawValue: mark.status)
        else { return nil }
        return ReportSuggestion.Incoming(
            replyItemID: mark.id, author: reviewer, proposal: .status(status, of: song))
    }

    /// `goal` as Today keeps one: its number, when it has one, with the
    /// item whose reps count, its song as found in `songs`, or that song's
    /// part; in the reviewer's words alone for a song or a part not
    /// there, checked off by hand.
    private func proposal(
        of goal: SuggestedGoal, songs: SongsByName
    ) -> ReportSuggestion.Proposal {
        .goal(
            aim(of: goal, songs: songs) ?? .words(goal.text),
            dueBy: DayNumber(goal.day, in: calendar))
    }

    /// What `goal`'s number aims at, on its song as found in `songs` or
    /// that song's part, a tempo as a share of the song's full speed now;
    /// nil for a goal in words, on a song not there, on a part that song
    /// has never had or no longer has, or a tempo on a song with none.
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
    /// song not there, or a part the journal keeps of no song or another:
    /// removed since the reviewer read it, or of another song of that
    /// title.
    private func item(
        song: String, part: PracticeReport.Part?, in songs: SongsByName
    ) -> PracticeItem? {
        guard let found = songs.song(titled: song) else { return nil }
        guard let part else { return .song(found) }
        return songs.parts[part.id] == found ? .section(id: part.id) : nil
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
    /// The song of each part the reply's goals name that the journal
    /// keeps, retired or not.
    let parts: [SectionID: SongID]

    /// The song titled `title`: the latest the report's sessions played,
    /// which the reviewer read, when the library has it still; else the
    /// first of the library's.
    func song(titled title: String) -> SongID? {
        let titled = Set(inLibrary.filter { $0.title == title }.map(\.id))
        return practiced.first(where: titled.contains)
            ?? inLibrary.first { $0.title == title }?.id
    }
}
