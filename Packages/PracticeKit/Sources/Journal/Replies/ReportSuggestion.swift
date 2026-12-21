import Foundation
import PracticeVocabulary
import SwiftData

/// Something a reviewer suggested, waiting for the person to accept or
/// decline it: a goal, or a song's new status.
@Model
public final class ReportSuggestion: PracticeItemColumns {
    #Index<ReportSuggestion>([\.replyItemID])

    /// What is suggested.
    public enum Kind: String, CaseIterable, Sendable {
        /// A goal.
        case goal
        /// A song's status.
        case status
    }

    /// What a suggestion proposes, as a reply brings it in.
    public enum Proposal: Equatable, Sendable {
        /// A goal aiming at `aim`, due by `dueBy`.
        case goal(Goal.Aim, dueBy: DayNumber)
        /// `song`'s status.
        case status(SongProgress.Status, of: SongID)
    }

    /// A suggestion as a reply brings it in.
    public struct Incoming: Equatable, Sendable {
        /// The reviewer's identity for it, the same in every send.
        public let replyItemID: UUID
        /// Who suggested it.
        public let author: String
        /// What it proposes.
        public let proposal: Proposal

        /// `proposal` by `author`, the reply's item `replyItemID`.
        public init(replyItemID: UUID, author: String, proposal: Proposal) {
            self.replyItemID = replyItemID
            self.author = author
            self.proposal = proposal
        }
    }

    /// The identity.
    public internal(set) var id = UUID()
    /// Whose journal it is in.
    public internal(set) var person: Person
    /// The reviewer's identity for it, which every send of it carries.
    public internal(set) var replyItemID = UUID()
    /// Who suggested it.
    public internal(set) var author = ""
    /// When the reviewer sent the reply it last came in.
    public internal(set) var sentAt = Date.distantPast
    /// A ``Kind`` raw value.
    var kindValue = Kind.goal.rawValue
    /// A ``SuggestionAnswer`` raw value.
    var answerValue = SuggestionAnswer.pending.rawValue
    /// A goal in words' words; nil for a measured goal, which the app says
    /// from its aim, and for a status.
    var words: String?
    /// A goal's kind, as a ``Goal/Kind`` raw value.
    var goalKindValue: String?
    /// A tempo goal's tempo, as a share of its song's full speed: a
    /// reviewer suggests a tempo on a song or its part alone.
    var goalTargetSpeed: Double?
    /// A streak goal's clean runs in a row.
    var goalTargetCount: Int?
    /// A time goal's minutes of practice.
    var goalTargetMinutes: Int?
    /// The day a goal is due by, as a ``DayNumber`` raw value.
    var dayValue: Int?
    /// The kind of a goal's item, or ``PracticeItemKind/song`` for a
    /// status's song, as a ``PracticeItemKind`` raw value.
    var itemKindValue: String?
    /// The song of a goal's song item, or of a status.
    var itemSong: SongRecord?
    /// A goal's section item, one way: a section names no song, which is
    /// the section's.
    var itemSection: SectionRecord?
    /// A goal's scale or chord change item, by id.
    var itemID: String?
    /// A status, as a ``SongProgress/Status`` raw value.
    var statusValue: String?

    /// A suggestion of `kind` by `author`, the reply's item
    /// `replyItemID`, in `person`'s journal, from a reply sent at
    /// `sentAt`; what it proposes is set by the journal.
    init(replyItemID: UUID, author: String, kind: Kind, for person: Person, sentAt: Date) {
        self.person = person
        self.replyItemID = replyItemID
        self.author = author
        kindValue = kind.rawValue
        self.sentAt = sentAt
    }

    /// What is suggested.
    public var kind: Kind { Kind(rawValue: kindValue) ?? .goal }
    /// Where the person stands on it.
    public internal(set) var answer: SuggestionAnswer {
        get { SuggestionAnswer(rawValue: answerValue) ?? .pending }
        set { answerValue = newValue.rawValue }
    }
    /// The day a goal is due by; nil for a status.
    public var dueBy: DayNumber? { dayValue.map(DayNumber.init(kept:)) }
    /// A status's song; nil for a goal.
    public var song: SongID? { kind == .status ? itemSong?.songID : nil }
    /// What a goal suggested aims at; nil for a status.
    public var aim: Goal.Aim? {
        if case .goal(let aim, _) = proposal { aim } else { nil }
    }
    /// The status suggested; nil for a goal.
    public var status: SongProgress.Status? {
        statusValue.flatMap(SongProgress.Status.init(rawValue:))
    }

    /// Clears what it proposes, for the journal to set anew.
    func clearProposal() {
        words = nil
        goalKindValue = nil
        (goalTargetSpeed, goalTargetCount, goalTargetMinutes) = (nil, nil, nil)
        dayValue = nil
        itemKindValue = nil
        itemSong = nil
        itemSection = nil
        itemID = nil
        statusValue = nil
    }

    /// A goal's one number, in the column named for what it counts; nil
    /// with none, or more than one.
    var keptTarget: Goal.KeptTarget? {
        Goal.KeptTarget(
            kept: [
                goalTargetSpeed.map { .tempo(.speed($0)) },
                goalTargetCount.map(Goal.KeptTarget.count),
                goalTargetMinutes.map(Goal.KeptTarget.minutes),
            ])
    }

    /// Keeps `target`, a suggested goal's number, in its column: a tempo
    /// only as a speed (``Journal/Failure/wrongKindOfTempo``).
    func keep(_ target: Goal.KeptTarget?) throws {
        switch target {
        case .tempo(.speed(let speed)): goalTargetSpeed = speed
        case .tempo(.bpm): throw Journal.Failure.wrongKindOfTempo
        case .count(let count): goalTargetCount = count
        case .minutes(let minutes): goalTargetMinutes = minutes
        case nil: break
        }
    }

    /// What it proposes; nil only for a row the journal didn't write.
    var proposal: Proposal? {
        switch kind {
        case .goal:
            guard let dueBy, let goalKind = goalKindValue.flatMap(Goal.Kind.init(rawValue:)),
                let aim = Goal.Aim(
                    kind: goalKind, words: words, target: keptTarget, item: keptItem)
            else { return nil }
            return .goal(aim, dueBy: dueBy)
        case .status:
            guard let status, let song else { return nil }
            return .status(status, of: song)
        }
    }
}
