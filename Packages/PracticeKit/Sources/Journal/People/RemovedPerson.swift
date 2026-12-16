import Foundation
import SwiftData

/// Someone removed from the people: hidden from the moment the removal
/// begins, and kept after it ends. While a ``Person`` with its ID is still
/// there, the removal hasn't finished, and the next open carries it on.
@Model
final class RemovedPerson {
    /// The person's identity, one row each: a removal begun again writes
    /// none (``Journal/beginRemoving(_:at:)``).
    var id = UUID()
    /// When their removal began.
    var removedAt = Date.now

    /// The person `id`, removed at `date`.
    init(id: UUID, removedAt date: Date) {
        self.id = id
        removedAt = date
    }
}
