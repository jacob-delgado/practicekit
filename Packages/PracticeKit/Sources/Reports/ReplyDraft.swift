import Foundation
import PracticeVocabulary

/// A reviewer's reply as it is written: comments on all the report's
/// days, on its sessions and on its days, goals suggested and progress
/// marks. Each keeps the identity it was given as it was first written,
/// so the same reply sent twice (saved again with a word added, or after
/// AirDrop failed) is taken in once, and the latest send wins: a comment
/// or mark edited since an earlier send replaces what that one brought,
/// and a mark answered already is offered again as changed. Kept with
/// its report once sent (``ReplyDrafts``), it keeps them however often
/// the report is opened again.
public struct ReplyDraft: Codable, Equatable, Sendable {
    /// What a comment is on.
    private enum Subject: Codable, Hashable, Sendable {
        case allTheDays
        case session(UUID)
        case day(Date)
    }

    /// A comment as written so far, and its identity.
    private struct Written: Codable, Equatable, Sendable {
        let id: UUID
        var text: String

        /// Whether nothing but spaces is written.
        var isBlank: Bool { text.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    private var written: [Subject: Written] = [:]
    /// The sessions commented on, in the order first written on.
    private var sessions: [UUID] = []
    /// The marks, by song.
    private var marked: [SongID: PracticeReport.SongStatus] = [:]
    /// The goals suggested, in the order suggested.
    public var suggestedGoals: [PracticeReport.SuggestedGoal] = [] {
        didSet {
            let kept = Set(suggestedGoals.map(\.id))
            removedGoals.formUnion(oldValue.map(\.id).filter { !kept.contains($0) })
        }
    }
    /// The goals suggested and then removed, which a send takes back.
    private var removedGoals: Set<UUID> = []

    /// The kept file's format: raised when a field changes meaning, not
    /// when one is added. A field missing from the file reads as empty,
    /// so a reply kept by another version still reads, and its next send
    /// keeps the identities it has. Version 2 marks songs by identity, not
    /// by title; a reply kept by version 1 answers a report this version
    /// no longer opens.
    public static let currentVersion = 2

    private enum CodingKeys: String, CodingKey {
        case version, written, sessions, marked, suggestedGoals, removedGoals
    }

    /// Nothing written or marked yet.
    public init() {}

    /// The reply kept in `decoder`, any field it lacks empty; one a newer
    /// version kept is refused, as its fields may mean something else.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        guard version <= Self.currentVersion else {
            throw DecodingError.dataCorruptedError(
                forKey: .version, in: container,
                debugDescription: "Kept by a newer version, \(version).")
        }
        written = try container.decodeIfPresent([Subject: Written].self, forKey: .written) ?? [:]
        sessions = try container.decodeIfPresent([UUID].self, forKey: .sessions) ?? []
        let marks =
            try container.decodeIfPresent([PracticeReport.SongStatus].self, forKey: .marked) ?? []
        marked = Dictionary(marks.map { ($0.song.id, $0) }) { _, later in later }
        suggestedGoals =
            try container.decodeIfPresent(
                [PracticeReport.SuggestedGoal].self, forKey: .suggestedGoals) ?? []
        removedGoals = try container.decodeIfPresent(Set<UUID>.self, forKey: .removedGoals) ?? []
    }

    /// Writes the reply, with this format's version.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.currentVersion, forKey: .version)
        try container.encode(written, forKey: .written)
        try container.encode(sessions, forKey: .sessions)
        try container.encode(
            marked.values.sorted { $0.song.precedes($1.song) }, forKey: .marked)
        try container.encode(suggestedGoals, forKey: .suggestedGoals)
        try container.encode(removedGoals, forKey: .removedGoals)
    }

    /// The reply to `report` that sending it saves, signed by `reviewer`
    /// at `date`: the comments written, the goals suggested, and the marks
    /// that change a song's status in the report; and what was taken out
    /// since it was written, for a send before to be taken back.
    public func reply(
        to report: PracticeReport, by reviewer: String, at date: Date = .now
    ) -> PracticeReport {
        var reply = report.reply(by: reviewer, at: date)
        reply.comments = comments
        reply.suggestedGoals = suggestedGoals
        reply.marks = marks(changing: report.songs)
        reply.takenBack = takenOut(changing: report.songs)
        return reply
    }

    /// The comment on all the report's days.
    public var onAllTheDays: String {
        get { text(on: .allTheDays) }
        set { write(newValue, on: .allTheDays) }
    }

    /// The comment on the session `id`.
    public subscript(session id: UUID) -> String {
        get { text(on: .session(id)) }
        set { write(newValue, on: .session(id)) }
    }

    /// The comment on `day`, the start of a day.
    public subscript(day day: Date) -> String {
        get { text(on: .day(day)) }
        set { write(newValue, on: .day(day)) }
    }

    private func text(on subject: Subject) -> String { written[subject]?.text ?? "" }

    private mutating func write(_ text: String, on subject: Subject) {
        guard written[subject] == nil else {
            written[subject]?.text = text
            return
        }
        written[subject] = Written(id: UUID(), text: text)
        if case .session(let id) = subject { sessions.append(id) }
    }

    /// The comments written, blank ones left out: on all the days, then
    /// on sessions, then on each day in order.
    private var comments: [PracticeReport.Comment] {
        let days = written.keys.compactMap { subject in
            if case .day(let day) = subject { day } else { nil }
        }
        let subjects =
            [Subject.allTheDays] + sessions.map(Subject.session) + days.sorted().map(Subject.day)
        return subjects.compactMap { subject in
            guard let comment = written[subject], !comment.isBlank else { return nil }
            return switch subject {
            case .allTheDays:
                PracticeReport.Comment(id: comment.id, sessionID: nil, day: nil, text: comment.text)
            case .session(let session):
                PracticeReport.Comment(
                    id: comment.id, sessionID: session, day: nil, text: comment.text)
            case .day(let day):
                PracticeReport.Comment(id: comment.id, sessionID: nil, day: day, text: comment.text)
            }
        }
    }

    /// This reply, written while the one sent before, `kept`, couldn't be
    /// read, or kept as written since it was, going on from it: what is
    /// written or marked here wins, under the identity `kept` sent it
    /// with, so a send replaces that one's rather than bringing it twice;
    /// what only `kept` has stays, and the goals of both are suggested. A
    /// comment left blank wins only when it went on from `kept`'s, under
    /// its identity, as one cleared since; so does a goal removed since.
    /// A blank reply going on from `kept` is `kept`.
    public func goingOn(from kept: ReplyDraft) -> ReplyDraft {
        var going = kept
        for (subject, comment) in written
        where !comment.isBlank || kept.written[subject]?.id == comment.id {
            going.written[subject] = Written(
                id: kept.written[subject]?.id ?? comment.id, text: comment.text)
        }
        going.sessions += sessions.filter { session in
            !kept.sessions.contains(session) && going.written[.session(session)] != nil
        }
        for (song, mark) in marked {
            going.marked[song] = PracticeReport.SongStatus(
                id: kept.marked[song]?.id ?? mark.id, song: mark.song, status: mark.status)
        }
        let keptGoals = Set(kept.suggestedGoals.map(\.id))
        going.suggestedGoals += suggestedGoals.filter { !keptGoals.contains($0.id) }
        going.suggestedGoals.removeAll { removedGoals.contains($0.id) }
        going.removedGoals.formUnion(removedGoals)
        return going
    }

    /// The status `song` is marked as: its status in the report until it
    /// is marked.
    public func status(of song: PracticeReport.SongStatus) -> String {
        marked[song.song.id]?.status ?? song.status
    }

    /// Marks `song` as `status`.
    public mutating func mark(_ song: PracticeReport.Song, as status: String) {
        marked[song.id] = PracticeReport.SongStatus(
            id: marked[song.id]?.id ?? UUID(), song: song, status: status)
    }

    /// The marks that change a status `songs` have in the report.
    private func marks(changing songs: [PracticeReport.SongStatus]) -> [PracticeReport.SongStatus] {
        songs.compactMap { song in
            guard let mark = marked[song.song.id], mark.status != song.status else { return nil }
            return mark
        }
    }

    /// What was written and taken out again: comments cleared, goals
    /// removed, and marks put back as `songs` have them in the report.
    private func takenOut(changing songs: [PracticeReport.SongStatus]) -> [UUID] {
        let cleared = written.values.filter(\.isBlank).map(\.id)
        let putBack = songs.compactMap { song in
            marked[song.song.id].flatMap { $0.status == song.status ? $0.id : nil }
        }
        return (cleared + putBack + removedGoals).sorted { $0.uuidString < $1.uuidString }
    }
}
