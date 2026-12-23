import Foundation

/// The review windows' replies Quit keeps and asks about: each open
/// window's, and a closed window's whose reply couldn't be kept, held so
/// Quit asks about it again and tries it again, unless a window shows the
/// same reply, to its report by its reviewer: that one went on from what
/// was kept, so it is the newer, and the closed one's, kept over it,
/// would undo it. Another reviewer's reply to the report is another.
@MainActor
public struct ReviewsAtQuit {
    private struct Weak {
        weak var review: ReviewModel?
    }

    private var open: [Weak] = []
    private var closed: [ReviewModel] = []

    /// None yet: each window joins as it opens.
    public init() {}

    /// The open windows' replies.
    public var showing: [ReviewModel] { open.compactMap(\.review) }

    /// Every reply Quit asks about: the open windows', then those of
    /// windows closed that it holds.
    public var all: [ReviewModel] { showing + closed }

    /// The open window's reply to `report`, once read, if one shows it:
    /// the report opened again from another file of it comes to that
    /// window, as a second would keep its reply over the first's.
    public func review(showing report: UUID) -> ReviewModel? {
        showing.first { $0.report?.id == report }
    }

    /// `review`, a review window's reply, takes part in Quit while its
    /// window is open; joined once its report is read, it lets go of a
    /// closed window's same reply.
    public mutating func join(_ review: ReviewModel) {
        open.removeAll { $0.review == nil || $0.review === review }
        open.append(Weak(review: review))
        if let shown = review.replyID { closed.removeAll { $0.replyID == shown } }
    }

    /// `review`'s window closed: held for Quit to ask about again while
    /// its reply couldn't be kept, as the window's own question was
    /// answered Close Anyway, or the keeping failed as it closed, unless
    /// another window shows the same reply.
    public mutating func closed(_ review: ReviewModel) {
        open.removeAll { $0.review == nil || $0.review === review }
        guard review.lostAtQuit != nil, !closed.contains(where: { $0 === review }) else {
            return
        }
        let reply = review.replyID
        guard !showing.contains(where: { $0.replyID == reply }) else { return }
        closed.append(review)
    }
}
