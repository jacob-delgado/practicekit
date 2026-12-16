/// How a question went.
public enum QuizOutcome: String, Hashable, Sendable, Codable {
    case right
    case wrong
    /// The quiz ended before it was answered; it counts as wrong in the
    /// score but doesn't move the rating.
    case unanswered
}
