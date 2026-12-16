import Foundation
import SwiftData

/// A rule of the journal's that rows break (``Journal/invariantViolations()``).
@_spi(JournalInvariants)
public struct InvariantViolation: Equatable, Sendable {
    /// The rule, as `docs/data-model.md` names it: "key SongProgress
    /// (person, song)".
    public let rule: String
    /// How many rows break it, a row once for each way it does.
    public let rows: Int
}

extension Journal {
    /// Every rule the journal's rows break, each with how many rows break
    /// it: none in a journal that holds together. Every rule is a fetch,
    /// read in a context of its own, released after, so the writing
    /// context holds nothing more. For tests and Debug launches: on a
    /// decade of practice, it reads every row of some kinds.
    @_spi(JournalInvariants)
    public func invariantViolations() throws -> [InvariantViolation] {
        let context = ModelContext(container)
        return try Self.invariantRules.compactMap { rule in
            let rows = try rule.brokenRows(context)
            return rows > 0 ? InvariantViolation(rule: rule.name, rows: rows) : nil
        }
    }

    /// The names of the rules ``invariantViolations()`` checks.
    @_spi(JournalInvariants)
    public static var invariantRuleNames: [String] { invariantRules.map(\.name) }

    /// Every one-way link, as "PlayTime.person -> Person", as the shape
    /// listing lists it.
    @_spi(JournalInvariants)
    public static var oneWayLinkNames: [String] {
        oneWayLinks.map { "\($0.model).\($0.link) -> \($0.parent)" }
    }

    /// How many rows the journal holds of each model, by its name.
    @_spi(JournalInvariants)
    public func rowCounts() throws -> [String: Int] {
        let context = ModelContext(container)
        return Dictionary(
            uniqueKeysWithValues: try Self.models.map {
                (String(describing: $0), try Self.count(of: $0, in: context))
            })
    }

    private static func count<Model: PersistentModel>(
        of _: Model.Type, in context: ModelContext
    ) throws -> Int {
        try context.fetchCount(FetchDescriptor<Model>())
    }
}
