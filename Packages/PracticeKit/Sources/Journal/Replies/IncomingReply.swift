import Foundation

/// A reviewer's reply as the journal takes it in, all of one send: its
/// comments, its suggestions, and the items the reviewer took out since
/// an earlier send.
public struct IncomingReply: Equatable, Sendable {
    /// What taking in a reply did: what it brought, and what it took back.
    public struct TakenIn: Equatable, Sendable {
        /// Comments, goals and marks new, or edited since an earlier send.
        public var brought: Int
        /// What the reviewer took out since an earlier send, gone now.
        public var takenBack: Int

        /// A reply that brought `brought` and took back `takenBack`.
        public init(brought: Int, takenBack: Int) {
            self.brought = brought
            self.takenBack = takenBack
        }

        /// A reply that changed nothing: taken in already, or every item
        /// in it replaced by a later reply.
        public static let nothing = TakenIn(brought: 0, takenBack: 0)
    }

    /// When the reviewer sent it.
    public let sentAt: Date
    /// Its comments.
    public let comments: [ReportComment.Incoming]
    /// Its goals and marks, each waiting for the person's answer.
    public let suggestions: [ReportSuggestion.Incoming]
    /// The reviewer's identities of the items taken out since an earlier
    /// send.
    public let takenBack: [UUID]

    /// A reply sent at `sentAt` with `comments` and `suggestions`, taking
    /// back `takenBack`.
    public init(
        sentAt: Date, comments: [ReportComment.Incoming],
        suggestions: [ReportSuggestion.Incoming], takenBack: [UUID]
    ) {
        self.sentAt = sentAt
        self.comments = comments
        self.suggestions = suggestions
        self.takenBack = takenBack
    }
}
