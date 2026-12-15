import Foundation

/// The review windows' replies Quit keeps and asks about: each open
/// window's, and a closed window's whose reply couldn't be kept, held so
/// Quit asks about it again.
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
    public var all: [ReviewModel] {
        let showing = showing
        return showing + closed.filter { held in !showing.contains { $0 === held } }
    }

    /// `review`, a review window's reply, takes part in Quit while its
    /// window is open.
    public mutating func join(_ review: ReviewModel) {
        open.removeAll { $0.review == nil || $0.review === review }
        open.append(Weak(review: review))
    }

    /// `review`'s window closed: held for Quit to ask about again while
    /// its reply couldn't be kept, as the window's own question was
    /// answered Close Anyway, or the keeping failed as it closed.
    public mutating func closed(_ review: ReviewModel) {
        guard review.lostAtQuit != nil, !closed.contains(where: { $0 === review }) else {
            return
        }
        closed.append(review)
    }
}
