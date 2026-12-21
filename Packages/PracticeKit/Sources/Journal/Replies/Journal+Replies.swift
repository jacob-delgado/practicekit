import Foundation
import PracticeVocabulary
import SwiftData

/// One reply item's state in a person's journal.
typealias ReplyState = ReplyItemState<ReportSuggestion.Proposal>

/// The rows that hold one reply item of one person: a comment or a
/// suggestion while it is held, a taken-back mark once taken back, or none.
private struct ReplyRows {
    let comment: ReportComment?
    let suggestion: ReportSuggestion?
    let takenBack: TakenBackReplyItem?

    /// The state the rows hold.
    var state: ReplyState {
        if let comment { return .held(sentAt: comment.sentAt, .comment(text: comment.text)) }
        if let suggestion, let proposal = suggestion.proposal {
            return .held(
                sentAt: suggestion.sentAt, .suggestion(proposal, answer: suggestion.answer))
        }
        if let takenBack { return .takenBack(sentAt: takenBack.sentAt) }
        return .absent
    }
}

extension ReplyState {
    /// The item held; nil when none is.
    fileprivate var held: ReplyItem<ReportSuggestion.Proposal>? {
        if case .held(_, let item) = self { item } else { nil }
    }
}

extension Journal {
    /// Takes in `comment` for `person`, from a reply the reviewer sent at
    /// `sentAt`, arriving at `date`, as the reply's rules say
    /// (``ReplyItemState``): new, it is added; held already, a later send
    /// gives it its text; taken back, a later send brings it back. Another
    /// person's item of its identity is theirs: the comment is refused and
    /// theirs left alone; so is a comment about another person's session.
    /// Returns whether anything was added or changed.
    @discardableResult
    public func receive(
        _ comment: ReportComment.Incoming, for person: Person, sentAt: Date, at date: Date = .now
    ) throws -> Bool {
        try write { try take(comment, for: person, sentAt: sentAt, at: date) }
    }

    /// Takes in `suggestion` for `person`, waiting for an answer, from a
    /// reply the reviewer sent at `sentAt`, as the reply's rules say
    /// (``ReplyItemState``): new, it is added; held already, a later send
    /// that proposes something else waits for an answer again, though it
    /// had one; taken back, a later send brings it back. Another person's
    /// item of its identity is theirs: the suggestion is refused and
    /// theirs left alone. Returns whether anything was added or changed.
    @discardableResult
    public func receive(
        _ suggestion: ReportSuggestion.Incoming, for person: Person, sentAt: Date
    ) throws -> Bool {
        try write { try take(suggestion, for: person, sentAt: sentAt) }
    }

    /// Takes back `person`'s comment or suggestion `replyItemID`, which a
    /// reply the reviewer sent at `sentAt` took out, as the reply's rules
    /// say (``ReplyItemState``): a later send takes back a comment, and a
    /// suggestion still waiting for an answer; one answered stays as the
    /// person answered it. Another person's item of that identity is
    /// theirs, and stays. Returns whether anything went.
    @discardableResult
    public func takeBack(_ replyItemID: UUID, sentAt: Date, for person: Person) throws -> Bool {
        try write { try take(back: replyItemID, sentAt: sentAt, for: person) }
    }

    /// Takes in `reply` for `person`, arriving at `date`, in one write, so
    /// all of it comes in or none does: its comments and its suggestions,
    /// each as ``receive(_:for:sentAt:at:)`` and ``receive(_:for:sentAt:)``
    /// take one in, then what it took back, as ``takeBack(_:sentAt:for:)``
    /// does. An item the journal refuses leaves the whole reply out, and
    /// its error is rethrown.
    public func receive(
        _ reply: IncomingReply, for person: Person, at date: Date = .now
    ) throws -> IncomingReply.TakenIn {
        try write {
            let comments = try reply.comments.filter {
                try take($0, for: person, sentAt: reply.sentAt, at: date)
            }
            let suggestions = try reply.suggestions.filter {
                try take($0, for: person, sentAt: reply.sentAt)
            }
            let takenBack = try reply.takenBack.filter {
                try take(back: $0, sentAt: reply.sentAt, for: person)
            }
            return IncomingReply.TakenIn(
                brought: comments.count + suggestions.count, takenBack: takenBack.count)
        }
    }

    /// Takes in `comment`, as ``receive(_:for:sentAt:at:)`` says, within a
    /// write; returns whether anything was added or changed.
    private func take(
        _ comment: ReportComment.Incoming, for person: Person, sentAt: Date, at date: Date
    ) throws -> Bool {
        let id = comment.replyItemID
        guard try !isAnotherPersons(id, besides: person) else { return false }
        if case .session(let session) = comment.subject {
            guard try !isAnotherPersonsSession(session, besides: person) else { return false }
        }
        let rows = try replyRows(of: id, for: person)
        let old = rows.state
        let new = old.receiving(.comment(text: comment.text), sentAt: sentAt)
        guard new != old, case .held(let sent, .comment(let text)) = new else { return false }
        if let kept = rows.comment {
            kept.text = text
            kept.sentAt = sent
        } else {
            rows.takenBack.map(context.delete)
            rows.suggestion.map(context.delete)
            context.insert(ReportComment(comment, for: person, sentAt: sent, receivedAt: date))
        }
        return new.held != old.held
    }

    /// Takes in `suggestion`, as ``receive(_:for:sentAt:)`` says, within a
    /// write; returns whether anything was added or changed.
    private func take(
        _ suggestion: ReportSuggestion.Incoming, for person: Person, sentAt: Date
    ) throws -> Bool {
        let id = suggestion.replyItemID
        guard try !isAnotherPersons(id, besides: person) else { return false }
        let rows = try replyRows(of: id, for: person)
        let old = rows.state
        let new = old.receiving(
            .suggestion(suggestion.proposal, answer: .pending), sentAt: sentAt)
        guard new != old, case .held(let sent, .suggestion(let proposal, let answer)) = new
        else { return false }
        let kept =
            rows.suggestion
            ?? {
                rows.takenBack.map(context.delete)
                rows.comment.map(context.delete)
                let new = ReportSuggestion(
                    replyItemID: id, author: suggestion.author, kind: proposal.kind,
                    for: person, sentAt: sent)
                context.insert(new)
                return new
            }()
        try keep(proposal, in: kept)
        kept.answer = answer
        kept.sentAt = sent
        return new.held != old.held
    }

    /// Takes back `replyItemID`, as ``takeBack(_:sentAt:for:)`` says,
    /// within a write; returns whether anything went.
    private func take(back replyItemID: UUID, sentAt: Date, for person: Person) throws -> Bool {
        let rows = try replyRows(of: replyItemID, for: person)
        let old = rows.state
        switch old.takingBack(sentAt: sentAt) {
        case .takenBack(let sent):
            rows.comment.map(context.delete)
            rows.suggestion.map(context.delete)
            if let kept = rows.takenBack {
                kept.sentAt = sent
            } else {
                context.insert(TakenBackReplyItem(replyItemID, for: person, sentAt: sent))
            }
            return old.held != nil
        case .held(let sent, _) where sent != rows.suggestion?.sentAt:
            rows.suggestion?.sentAt = sent
            return false
        case .held, .absent:
            return false
        }
    }

    /// `person`'s comments from reviewers, oldest first.
    public func comments(for person: Person) throws -> [ReportComment] {
        let id = person.persistentModelID
        return try context.fetch(
            FetchDescriptor<ReportComment>(
                predicate: #Predicate { $0.person.persistentModelID == id },
                sortBy: [SortDescriptor(\.receivedAt)]))
    }

    /// `person`'s comments on a report's days as a whole, with those days,
    /// that are about any day in `interval`, oldest first.
    public func periodComments(
        for person: Person, in interval: DateInterval
    ) throws -> [PeriodComment] {
        try comments(for: person).compactMap { comment in
            guard case .period(let days) = comment.subject else { return nil }
            let period = PeriodComment(comment: comment, days: days)
            return period.lastDay >= interval.start && days.start < interval.end ? period : nil
        }
    }

    /// `person`'s suggestions still waiting for an answer.
    public func pendingSuggestions(for person: Person) throws -> [ReportSuggestion] {
        let id = person.persistentModelID
        let pending = SuggestionAnswer.pending.rawValue
        return try context.fetch(
            FetchDescriptor<ReportSuggestion>(
                predicate: #Predicate {
                    $0.person.persistentModelID == id && $0.answerValue == pending
                }))
    }

    /// Accepts `suggestion` at `date`: a goal is the reviewer's, with its
    /// number when it has one, from that day until the day it is due by,
    /// or that day alone once that day has passed; a status becomes the
    /// song's. One a later reply took back since it was read is gone, and
    /// accepting it changes nothing.
    public func accept(
        _ suggestion: ReportSuggestion, for person: Person, at date: Date = .now,
        calendar: Calendar = .current
    ) throws {
        try write {
            guard try isKept(suggestion) else { return }
            switch suggestion.proposal {
            case .goal(let aim, let dueBy):
                try insertGoal(
                    aim, source: .teacher, for: person, on: date, by: dueBy, calendar: calendar)
            case .status(let status, let song):
                try changeStatus(status, of: song, for: person, at: date)
            case nil:
                break
            }
            suggestion.answer = .accepted
        }
    }

    /// Declines `suggestion`; it stays recorded as declined. One a later
    /// reply took back since it was read is gone, and declining it
    /// changes nothing.
    public func decline(_ suggestion: ReportSuggestion) throws {
        try write {
            guard try isKept(suggestion) else { return }
            suggestion.answer = .declined
        }
    }

    /// The rows of `person`'s reply item `replyItemID`.
    private func replyRows(of replyItemID: UUID, for person: Person) throws -> ReplyRows {
        let personID = person.persistentModelID
        return ReplyRows(
            comment: try context.fetch(
                FetchDescriptor<ReportComment>(
                    predicate: #Predicate {
                        $0.replyItemID == replyItemID && $0.person.persistentModelID == personID
                    })
            ).first,
            suggestion: try context.fetch(
                FetchDescriptor<ReportSuggestion>(
                    predicate: #Predicate {
                        $0.replyItemID == replyItemID && $0.person.persistentModelID == personID
                    })
            ).first,
            takenBack: try context.fetch(
                FetchDescriptor<TakenBackReplyItem>(
                    predicate: #Predicate {
                        $0.replyItemID == replyItemID && $0.person.persistentModelID == personID
                    })
            ).first)
    }

    /// Whether someone other than `person` holds a comment or suggestion
    /// of the identity `replyItemID`: a reply comes from outside, and may
    /// name one.
    private func isAnotherPersons(_ replyItemID: UUID, besides person: Person) throws -> Bool {
        let personID = person.persistentModelID
        let comments = try context.fetchCount(
            FetchDescriptor<ReportComment>(
                predicate: #Predicate {
                    $0.replyItemID == replyItemID && $0.person.persistentModelID != personID
                }))
        let suggestions = try context.fetchCount(
            FetchDescriptor<ReportSuggestion>(
                predicate: #Predicate {
                    $0.replyItemID == replyItemID && $0.person.persistentModelID != personID
                }))
        return comments + suggestions > 0
    }

    /// Whether `sessionID` names a session of someone other than
    /// `person`: a reply comes from outside, and may name one.
    private func isAnotherPersonsSession(_ sessionID: UUID, besides person: Person) throws -> Bool {
        let personID = person.persistentModelID
        return try context.fetchCount(
            FetchDescriptor<PracticeSession>(
                predicate: #Predicate {
                    $0.id == sessionID && $0.person.persistentModelID != personID
                })) > 0
    }

    /// Keeps what `proposal` proposes in `kept`, cleared of what it
    /// proposed before.
    private func keep(_ proposal: ReportSuggestion.Proposal, in kept: ReportSuggestion) throws {
        kept.clearProposal()
        switch proposal {
        case .goal(let aim, let dueBy):
            guard aim.tempoFitsItsItem else { throw Failure.wrongKindOfTempo }
            kept.words = aim.words
            kept.goalKindValue = aim.kind.rawValue
            try kept.keep(aim.target)
            kept.dayValue = dueBy.rawValue
            if let item = aim.item { try keep(item, in: kept) }
        case .status(let status, let song):
            kept.statusValue = status.rawValue
            try keep(.song(song), in: kept)
        }
    }

    /// Whether `suggestion` is still in the journal, as a list read before
    /// a later reply took it back still holds it.
    private func isKept(_ suggestion: ReportSuggestion) throws -> Bool {
        let id = suggestion.id
        return try context.fetchCount(
            FetchDescriptor<ReportSuggestion>(predicate: #Predicate { $0.id == id })) > 0
    }
}

extension ReportSuggestion.Proposal {
    /// The kind of suggestion that proposes it.
    var kind: ReportSuggestion.Kind {
        switch self {
        case .goal: .goal
        case .status: .status
        }
    }
}
