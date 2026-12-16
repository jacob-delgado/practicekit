import Foundation
import SwiftData

/// A reviewer's comment or suggestion taken out of a reply, and when the
/// reply that took it out was sent: a reply sent before, opened again,
/// doesn't bring it back.
@Model
final class TakenBackReplyItem {
    #Index<TakenBackReplyItem>([\.replyItemID])

    /// The identity.
    var id = UUID()
    /// Whose journal it is in.
    var person: Person
    /// The reviewer's identity for the item.
    var replyItemID = UUID()
    /// When the reply that took it out was sent.
    var sentAt = Date.distantPast

    /// `replyItemID` taken out of `person`'s journal by a reply sent at
    /// `sentAt`.
    init(_ replyItemID: UUID, for person: Person, sentAt: Date) {
        self.person = person
        self.replyItemID = replyItemID
        self.sentAt = sentAt
    }
}
