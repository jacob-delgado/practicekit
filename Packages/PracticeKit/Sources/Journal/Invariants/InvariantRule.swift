import Foundation
import SwiftData

/// One rule the journal's rows keep, as a fetch that counts the rows
/// breaking it.
struct InvariantRule {
    /// A natural key a rule keeps: a model's columns no two rows share.
    struct NaturalKey {
        let model: String
        let columns: String
    }

    let name: String
    /// The natural keys it keeps, which the shape listing notes.
    var keys: [NaturalKey] = []
    /// Whether it walks a history row by row in memory (an order, a
    /// section's song, a chord's spelling, a session's day): seconds on a
    /// decade of practice, so a Debug launch leaves it to tests.
    var walksRows = false
    let brokenRows: @MainActor (ModelContext) throws -> Int

    /// No two rows of `Model` share their `columns`, as `key` reads them.
    static func key<Model: PersistentModel>(
        _: Model.Type, _ columns: String, _ key: @escaping @MainActor (Model) -> [AnyHashable]
    ) -> InvariantRule {
        let model = String(describing: Model.self)
        return InvariantRule(
            name: "key \(model) \(columns)", keys: [NaturalKey(model: model, columns: columns)]
        ) { context in
            sharing(try context.fetch(FetchDescriptor<Model>()).map(key))
        }
    }

    /// The rows of each parent hold positions 0 to one fewer than their
    /// count, as `position` reads them, grouped by `parent`.
    static func positions<Model: PersistentModel>(
        _ column: String, of _: Model.Type,
        in parent: @escaping @MainActor (Model) -> PersistentIdentifier,
        at position: @escaping @MainActor (Model) -> Int
    ) -> InvariantRule {
        let name = "order \(String(describing: Model.self)).\(column)"
        return InvariantRule(name: name, walksRows: true) { context in
            let rows = try context.fetch(FetchDescriptor<Model>())
            return Dictionary(grouping: rows, by: parent).values
                .filter { $0.map(position).sorted() != Array(0..<$0.count) }
                .reduce(0) { $0 + $1.count }
        }
    }

    /// No row of `Model` matches any of `broken`, the ways a row can
    /// break its face.
    static func face<Model: PersistentModel>(
        _ face: String, of _: Model.Type, _ broken: [Predicate<Model>]
    ) -> InvariantRule {
        InvariantRule(name: "face \(String(describing: Model.self)).\(face)") { context in
            try broken.reduce(0) { $0 + (try context.fetchCount(FetchDescriptor(predicate: $1))) }
        }
    }

    /// How many of `keys` another shares.
    static func sharing(_ keys: [[AnyHashable]]) -> Int {
        Dictionary(keys.map { ($0, 1) }, uniquingKeysWith: +).values.filter { $0 > 1 }
            .reduce(0, +)
    }
}
