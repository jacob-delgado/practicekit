import Foundation

/// Where the person stands on a reviewer's suggestion.
public enum SuggestionAnswer: String, CaseIterable, Sendable {
    case pending, accepted, declined
}

/// What a reviewer's reply holds for a person: a comment, or a suggestion
/// with the person's answer to it. `Proposal` is what a suggestion says.
public enum ReplyItem<Proposal: Equatable & Sendable>: Equatable, Sendable {
    /// A comment, as written.
    case comment(text: String)
    /// A suggestion, and the person's answer.
    case suggestion(Proposal, answer: SuggestionAnswer)
}

/// One comment's or suggestion's state in one person's journal, by the
/// replies that named it.
public enum ReplyItemState<Proposal: Equatable & Sendable>: Equatable, Sendable {
    /// No reply has named it.
    case absent
    /// Held, as the reply sent at `sentAt` gave it.
    case held(sentAt: Date, ReplyItem<Proposal>)
    /// Taken back by the reply sent at `sentAt`.
    case takenBack(sentAt: Date)

    /// The state once a reply sent at `sentAt` gives `item`. Only a reply
    /// sent after the one heard last changes it: one sent at the same
    /// moment is that reply again, and an earlier one, opened late, is
    /// overtaken.
    public func receiving(_ item: ReplyItem<Proposal>, sentAt: Date) -> Self {
        switch self {
        case .absent:
            .held(sentAt: sentAt, item)
        case .held(let heard, let held):
            sentAt > heard ? .held(sentAt: sentAt, held.taking(item)) : self
        case .takenBack(let heard):
            sentAt > heard ? .held(sentAt: sentAt, item) : self
        }
    }

    /// The state once a reply sent at `sentAt` takes it back, if that
    /// reply was sent after the one heard last: a comment goes, and a
    /// suggestion still waiting for an answer; one the person answered
    /// stays as they answered it. Taken back before it was heard of, it
    /// stays taken back when it comes in a reply sent earlier.
    public func takingBack(sentAt: Date) -> Self {
        switch self {
        case .absent:
            return .takenBack(sentAt: sentAt)
        case .held(let heard, let held):
            guard sentAt > heard else { return self }
            return held.isAnswered ? .held(sentAt: sentAt, held) : .takenBack(sentAt: sentAt)
        case .takenBack(let heard):
            return sentAt > heard ? .takenBack(sentAt: sentAt) : self
        }
    }
}

extension ReplyItem {
    /// Whether the person answered it: a suggestion accepted or declined.
    var isAnswered: Bool {
        guard case .suggestion(_, let answer) = self else { return false }
        return answer != .pending
    }

    /// This item as a later reply's copy, `later`, leaves it: a comment
    /// takes the new text; a suggestion that says something else waits
    /// for an answer again, as the copy does; one that says the same keeps
    /// its answer, unless it still waits and the copy was answered.
    func taking(_ later: ReplyItem) -> ReplyItem {
        guard
            case .suggestion(let proposal, let answer) = self,
            case .suggestion(let laterProposal, let laterAnswer) = later,
            proposal == laterProposal
        else { return later }
        return .suggestion(proposal, answer: answer == .pending ? laterAnswer : answer)
    }
}
