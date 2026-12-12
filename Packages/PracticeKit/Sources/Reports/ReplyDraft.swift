import Foundation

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
    private var marked: [String: PracticeReport.SongStatus] = [:]
    /// The goals suggested, in the order suggested.
    public var suggestedGoals: [PracticeReport.SuggestedGoal] = [] {
        didSet {
            let kept = Set(suggestedGoals.map(\.id))
            removedGoals.formUnion(oldValue.map(\.id).filter { !kept.contains($0) })
        }
    }
    /// The goals suggested and then removed, which a send takes back.
    private var removedGoals: Set<UUID> = []

    /// Nothing written or marked yet.
    public init() {}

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

    /// The status `song` is marked as: its status in the report until it
    /// is marked.
    public func status(of song: PracticeReport.SongStatus) -> String {
        marked[song.song]?.status ?? song.status
    }

    /// Marks `song` as `status`.
    public mutating func mark(_ song: String, as status: String) {
        marked[song] = PracticeReport.SongStatus(
            id: marked[song]?.id ?? UUID(), song: song, status: status)
    }

    /// The marks that change a status `songs` have in the report.
    private func marks(changing songs: [PracticeReport.SongStatus]) -> [PracticeReport.SongStatus] {
        songs.compactMap { song in
            guard let mark = marked[song.song], mark.status != song.status else { return nil }
            return mark
        }
    }

    /// What was written and taken out again: comments cleared, goals
    /// removed, and marks put back as `songs` have them in the report.
    private func takenOut(changing songs: [PracticeReport.SongStatus]) -> [UUID] {
        let cleared = written.values.filter(\.isBlank).map(\.id)
        let putBack = songs.compactMap { song in
            marked[song.song].flatMap { $0.status == song.status ? $0.id : nil }
        }
        return (cleared + putBack + removedGoals).sorted { $0.uuidString < $1.uuidString }
    }
}
