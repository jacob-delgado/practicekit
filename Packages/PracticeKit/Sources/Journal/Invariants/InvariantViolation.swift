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
        try violations(of: Self.invariantRules)
    }

    /// The rules the journal's rows break, of those a Debug launch checks
    /// as the journal opens: all but the rules that walk a history row by
    /// row, which tests check (``invariantViolations()``).
    @_spi(JournalInvariants)
    public func openingInvariantViolations() throws -> [InvariantViolation] {
        try violations(of: Self.invariantRules.filter { !$0.walksRows })
    }

    /// The rules the journal's rows break, of those that walk a history
    /// row by row: what tests check after every save.
    @_spi(JournalInvariants)
    public func walkingInvariantViolations() throws -> [InvariantViolation] {
        try violations(of: Self.invariantRules.filter(\.walksRows))
    }

    /// The names of the rules ``invariantViolations()`` checks.
    @_spi(JournalInvariants)
    public static var invariantRuleNames: [String] { invariantRules.map(\.name) }

    /// The names of the rules ``openingInvariantViolations()`` checks.
    @_spi(JournalInvariants)
    public static var openingInvariantRuleNames: [String] {
        invariantRules.filter { !$0.walksRows }.map(\.name)
    }

    private func violations(of rules: [InvariantRule]) throws -> [InvariantViolation] {
        let context = readingContext()
        return try rules.compactMap { rule in
            let rows = try rule.brokenRows(context)
            return rows > 0 ? InvariantViolation(rule: rule.name, rows: rows) : nil
        }
    }

    /// Every one-way link, as "PlayTime.person -> Person", as the shape
    /// listing lists it.
    @_spi(JournalInvariants)
    public static var oneWayLinkNames: [String] {
        oneWayLinks.map { "\($0.model).\($0.link) -> \($0.parent)" }
    }

    /// How many rows the journal holds of each model, by its name.
    @_spi(JournalInvariants)
    public func rowCounts() throws -> [String: Int] {
        let context = readingContext()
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
