import Foundation
import SwiftData

/// A column that stores an enum's raw value, made from its key path and
/// the enum: the shape listing names its values, and an open counts the
/// rows holding one no case has, from the one entry.
struct StoredEnumColumn: Sendable {
    /// What an open makes of a row holding a value no case has.
    enum Unnamed: Sendable {
        /// Refuses the journal as newer: only a newer PracticeKit writes
        /// such a value, and this build can't say what it means.
        case refused
        /// Opens it, as the column's reads say what a value they don't
        /// name means: the quiz's topics and ranks, which its bank tunes
        /// between versions, and its folds read whatever was kept.
        case read
    }

    /// The column as the listing names it, and every raw value its enum
    /// has.
    let listed: JournalShape.StoredEnum
    /// What an open makes of a value no case has.
    let unnamed: Unnamed
    /// How many rows hold a value no case has, read in the context given:
    /// only a newer PracticeKit writes one, as a raw value added raises no
    /// version.
    let rowsOfANewerBuild: @Sendable (ModelContext) throws -> Int
    /// Writes a filling into the column of every row, in the context
    /// given, unsaved; how many rows it wrote.
    let fill: @Sendable (ModelContext, Journal.StoredEnumFilling) throws -> Int

    /// The column `column`, storing `type`'s raw values, and what an open
    /// makes of one `type` doesn't have.
    init<Model: PersistentModel, Stored: CaseIterable & RawRepresentable>(
        _ column: KeyPath<Model, String> & Sendable, _ type: Stored.Type,
        unnamed: Unnamed = .refused
    ) where Stored.RawValue == String {
        self.unnamed = unnamed
        let known = type.allCases.map(\.rawValue)
        listed = .init(Self.name(of: column), type)
        rowsOfANewerBuild = { context in
            try context.fetchCount(
                FetchDescriptor(
                    predicate: Predicate<Model> { row in
                        PredicateExpressions.build_Negation(
                            PredicateExpressions.build_contains(
                                PredicateExpressions.build_Arg(known),
                                PredicateExpressions.build_KeyPath(root: row, keyPath: column)))
                    }))
        }
        fill = { context, filling in
            guard let value = filling.value(among: known, unknown: UUID().uuidString) else {
                return 0
            }
            return try Self.write(value, into: column, in: context)
        }
    }

    /// The column `column`, storing `type`'s raw values or nothing, and
    /// what an open makes of a value `type` doesn't have.
    init<Model: PersistentModel, Stored: CaseIterable & RawRepresentable>(
        _ column: KeyPath<Model, String?> & Sendable, _ type: Stored.Type,
        unnamed: Unnamed = .refused
    ) where Stored.RawValue == String {
        self.unnamed = unnamed
        let known = type.allCases.map(\.rawValue)
        // Compared as optionals, as the column is; nothing passes, tested
        // apart, as SwiftData can't translate `??`.
        let knownOrNothing: [String?] = known
        listed = .init(Self.name(of: column), type)
        rowsOfANewerBuild = { context in
            try context.fetchCount(
                FetchDescriptor(
                    predicate: Predicate<Model> { row in
                        PredicateExpressions.build_Conjunction(
                            lhs: PredicateExpressions.build_NotEqual(
                                lhs: PredicateExpressions.build_KeyPath(root: row, keyPath: column),
                                rhs: PredicateExpressions.build_NilLiteral()),
                            rhs: PredicateExpressions.build_Negation(
                                PredicateExpressions.build_contains(
                                    PredicateExpressions.build_Arg(knownOrNothing),
                                    PredicateExpressions.build_KeyPath(
                                        root: row, keyPath: column))))
                    }))
        }
        fill = { context, filling in
            switch filling {
            case .nothing:
                return try Self.write(String?.none, into: column, in: context)
            case .valueNoCaseHas, .value:
                guard let value = filling.value(among: known, unknown: UUID().uuidString) else {
                    return 0
                }
                return try Self.write(String?.some(value), into: column, in: context)
            }
        }
    }

    /// The column `column`, storing `type`'s numbers, and what an open
    /// makes of one `type` doesn't have.
    init<Model: PersistentModel, Stored: CaseIterable & RawRepresentable>(
        _ column: KeyPath<Model, Int> & Sendable, _ type: Stored.Type,
        unnamed: Unnamed = .refused
    ) where Stored.RawValue == Int {
        self.unnamed = unnamed
        let known = type.allCases.map(\.rawValue)
        listed = .init(Self.name(of: column), type)
        rowsOfANewerBuild = { context in
            try context.fetchCount(
                FetchDescriptor(
                    predicate: Predicate<Model> { row in
                        PredicateExpressions.build_Negation(
                            PredicateExpressions.build_contains(
                                PredicateExpressions.build_Arg(known),
                                PredicateExpressions.build_KeyPath(root: row, keyPath: column)))
                    }))
        }
        fill = { context, filling in
            guard let value = filling.value(among: known, unknown: (known.max() ?? 0) + 1) else {
                return 0
            }
            return try Self.write(value, into: column, in: context)
        }
    }

    /// The listing's name of `column`, "Goal.kindValue", from the key
    /// path's description. Only the listing reads it, and its test checks
    /// every name; the check an open makes reads the key path itself.
    private static func name(of column: AnyKeyPath) -> String {
        String(String(describing: column).dropFirst())
    }

    /// Writes `value` into `column` of every row of its model, in
    /// `context`, through SwiftData's own setter, as a newer build would;
    /// how many rows it wrote.
    private static func write<Model: PersistentModel, Value: Codable>(
        _ value: Value, into column: KeyPath<Model, Value>, in context: ModelContext
    ) throws -> Int {
        let rows = try context.fetch(FetchDescriptor<Model>())
        for row in rows { row.setValue(forKey: column, to: value) }
        return rows.count
    }
}

extension Journal {
    /// What a test writes into a stored enum's column.
    package enum StoredEnumFilling: Equatable, Sendable {
        /// A value no case of the enum has, as only a newer PracticeKit
        /// writes.
        case valueNoCaseHas
        /// Nothing, in a column that may hold nothing.
        case nothing
        /// The raw value of the enum's case at `index` of its cases.
        case value(at: Int)

        /// The value the filling names among `known`, or `unknown` for a
        /// value no case has; nil for nothing, or a case it hasn't.
        func value<Value>(among known: [Value], unknown: Value) -> Value? {
            switch self {
            case .valueNoCaseHas: unknown
            case .nothing: nil
            case .value(let index): known.indices.contains(index) ? known[index] : nil
            }
        }
    }

    /// Writes `filling` into the stored enum's column `column`
    /// ("Goal.kindValue") of every row of its model, and saves it past the
    /// write's checks, as a newer PracticeKit might; how many rows it
    /// wrote. A test's seam.
    package func fill(_ column: String, with filling: StoredEnumFilling) throws -> Int {
        guard let stored = Self.storedEnumColumns.first(where: { $0.listed.column == column })
        else { return 0 }
        let rows = try stored.fill(context, filling)
        try context.save()
        return rows
    }

    /// The open's check for values of a newer build, on the store at
    /// `store` opened read-only as the open opens it: how long the check
    /// alone took, and what it found. `just journal-timings`' seam, as
    /// the check counts rows at the first open after another build's.
    package static func timedNewerValuesCheck(
        inStoreAt store: URL
    ) throws -> (took: Duration, holdsThem: Bool) {
        let container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(
                schema: schema, url: store, allowsSave: false, cloudKitDatabase: .none))
        var holdsThem = false
        let took = try ContinuousClock().measure {
            holdsThem = try holdsValuesOfANewerBuild(in: container)
        }
        return (took, holdsThem)
    }

    /// Whether the journal in `container` holds a value no case of its
    /// enum has, which only a newer PracticeKit writes.
    nonisolated static func holdsValuesOfANewerBuild(in container: ModelContainer) throws -> Bool {
        let context = ModelContext(container)
        return try storedEnumColumns.filter { $0.unnamed == .refused }.contains {
            try $0.rowsOfANewerBuild(context) > 0
        }
    }
}
