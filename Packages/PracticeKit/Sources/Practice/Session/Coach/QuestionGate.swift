import Foundation

/// Whether a question about a review's run takes an answer yet. For a
/// moment after a question shows, it takes none: a second press meant
/// for the run, a moment late, or a held key, isn't an answer to a
/// question not yet read.
public enum QuestionGate: Equatable, Sendable {
    /// No question shows: the keys mark runs.
    case noQuestion
    /// A question shows since `askedAt`, and takes no answer yet.
    case opening(askedAt: Date)
    /// A question shows and takes answers.
    case open

    /// How long a question shows before it takes an answer, in seconds.
    public static let delay: TimeInterval = 0.4

    /// The gate at `date`: open once a question has shown for the delay,
    /// as it was otherwise.
    public func opened(at date: Date) -> QuestionGate {
        guard case .opening(let askedAt) = self, Self.hasWaited(since: askedAt, at: date) else {
            return self
        }
        return .open
    }

    /// Whether an answer given at `date` is taken: always with no
    /// question to answer, as a key then marks a run.
    public func takesAnswers(at date: Date) -> Bool {
        switch self {
        case .noQuestion, .open: true
        case .opening(let askedAt): Self.hasWaited(since: askedAt, at: date)
        }
    }

    private static func hasWaited(since askedAt: Date, at date: Date) -> Bool {
        date.timeIntervalSince(askedAt) >= delay
    }
}
