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
    }

    /// Takes in this reply, all of it or none: its comments go into the
    /// person's journal and its goals and marks wait there for the person
    /// to accept or decline.
    /// Anything already taken in is skipped, so importing twice adds
    /// nothing, unless this reply was sent after the one it came in and
    /// the reviewer has edited it since, when the edit replaces it, or
    /// taken it out, when it goes: a reply sent earlier, opened again,
    /// changes nothing. Returns how many items it brought and took back.
    /// A goal or a mark is on its song only while that song is among
    /// `songs`, the library's songs the journal knows; on any other, a
    /// goal comes in its words and a mark is left out.
    @MainActor
    @discardableResult
    public func takeIn(
        to journal: Journal, songs library: Set<SongID>, at date: Date = .now
    ) throws -> IncomingReply.TakenIn {
        guard kind == .reply else { throw ReplyFailure.notAReply }
        guard let person = try journal.people().first(where: { $0.id == personID }) else {
            throw ReplyFailure.unknownPerson
        }
        let songs = try knownSongs(in: journal, library: library)
        return try journal.receive(
            IncomingReply(
                sentAt: createdAt,
                comments: comments.map(incoming),
                suggestions: suggestedGoals.map { incoming($0, songs: songs) }
                    + marks.compactMap { incoming($0, songs: songs) },
                takenBack: takenBack),
            for: person, at: date)
    }

    /// The library's songs, with what the journal keeps of each: its
    /// tempo, and the parts the reply's goals name.
    @MainActor
    private func knownSongs(in journal: Journal, library: Set<SongID>) throws -> KnownSongs {
        let parts = Set(suggestedGoals.compactMap(\.target?.part?.id))
        return KnownSongs(
            inLibrary: library,
            tempos: try journal.songs(withIDs: library).mapValues(\.tempo),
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
        _ goal: SuggestedGoal, songs: KnownSongs
    ) -> ReportSuggestion.Incoming {
        ReportSuggestion.Incoming(
            replyItemID: goal.id, author: reviewer, proposal: proposal(of: goal, songs: songs))
    }

    /// `mark` as the journal takes it in; nil for a mark on a song not in
    /// `songs`, or of a status this version doesn't know.
    private func incoming(_ mark: SongStatus, songs: KnownSongs) -> ReportSuggestion.Incoming? {
        guard songs.inLibrary.contains(mark.song.id),
            let status = SongProgress.Status(rawValue: mark.status)
        else { return nil }
        return ReportSuggestion.Incoming(
            replyItemID: mark.id, author: reviewer, proposal: .status(status, of: mark.song.id))
    }

    /// `goal` as Today keeps one: its number, when it has one, with the
    /// item whose reps count, its song while `songs` has it, or that
    /// song's part; in the reviewer's words alone for a song or a part not
    /// there, checked off by hand.
    private func proposal(
        of goal: SuggestedGoal, songs: KnownSongs
    ) -> ReportSuggestion.Proposal {
        .goal(
            aim(of: goal, songs: songs) ?? .words(goal.text),
            dueBy: DayNumber(goal.day, in: calendar))
    }

    /// What `goal`'s number aims at, on its song while `songs` has it, or
    /// that song's part, a tempo as a share of the song's full speed now;
    /// nil for a goal in words, on a song not there, on a part that song
    /// has never had or no longer has, or a tempo on a song with none.
    private func aim(of goal: SuggestedGoal, songs: KnownSongs) -> Goal.Aim? {
        switch goal.target {
        case nil: return nil
        case .minutes(let minutes): return .minutes(minutes)
        case .tempo(let song, let bpm, let part):
            guard let speed = songs.tempos[song.id]?.speed(ofBPM: Double(bpm)) else {
                return nil
            }
            return item(song: song, part: part, in: songs).map { .tempo(.speed(speed), on: $0) }
        case .cleanStreak(let song, let count, let part):
            return item(song: song, part: part, in: songs).map { .streak(count: count, on: $0) }
        }
    }

    /// `song` while `songs` has it, or its `part`; nil for a song not
    /// there, or a part the journal keeps of no song or another: removed
    /// since the reviewer read it.
    private func item(
        song: PracticeReport.Song, part: PracticeReport.Part?, in songs: KnownSongs
    ) -> PracticeItem? {
        guard songs.inLibrary.contains(song.id) else { return nil }
        guard let part else { return .song(song.id) }
        return songs.parts[part.id] == song.id ? .section(id: part.id) : nil
    }
}

/// The library's songs a reply may name, and what the journal keeps of
/// them.
private struct KnownSongs {
    /// The library's songs the journal knows, as the caller found them.
    let inLibrary: Set<SongID>
    /// Each of their tempos, as the journal keeps it.
    let tempos: [SongID: SongTempo]
    /// The song of each part the reply's goals name that the journal
    /// keeps, retired or not.
    let parts: [SectionID: SongID]
}
