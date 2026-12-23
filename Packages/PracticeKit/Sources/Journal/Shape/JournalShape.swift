import CryptoKit
import Foundation
import SwiftData

/// A schema's shape as a plain listing, one line each, and the
/// fingerprint of its layout.
///
/// **Layout lines** come from SwiftData's `Schema` API alone: each model,
/// its indexes, its relationships (destination, to-one or to-many, inverse
/// or one way, optional or required) and its columns (type and
/// optionality). The fingerprint is the SHA-256 of these and nothing else.
/// **Notes** never change what a store holds, so the fingerprint skips
/// them: the version line, a model's owner and each relationship's delete
/// rule (lines that begin with `--`), and each stored enum's raw values.
public struct JournalShape: Sendable {
    /// Whose a model's rows are.
    public enum Owner: String, Sendable {
        /// A person's own practice, kept for them alone.
        case personsOwn = "person's own"
        /// This Mac's record: who practices on it.
        case macsRecord = "the Mac's record"
        /// A song's fact, the same for everyone.
        case songsFact = "a song's fact"
    }

    /// A column that stores an enum's raw value, and the raw values it may
    /// hold.
    public struct StoredEnum: Sendable {
        /// The model and column, as "Goal.kindValue".
        public let column: String
        /// Every raw value the enum has: a string as it is, a number with
        /// its case ("1=beginner").
        public let rawValues: [String]

        /// The column `column` storing `type`'s raw values.
        public init<Stored: CaseIterable & RawRepresentable>(_ column: String, _ type: Stored.Type)
        where Stored.RawValue == String {
            self.column = column
            rawValues = type.allCases.map(\.rawValue)
        }

        /// The column `column` storing `type`'s numbers, each listed with
        /// its case, as a number alone names none: a case renumbered, or
        /// two swapped, would read back a stored row as another.
        public init<Stored: CaseIterable & RawRepresentable>(_ column: String, _ type: Stored.Type)
        where Stored.RawValue == Int {
            self.column = column
            rawValues = type.allCases.map { "\($0.rawValue)=\($0)" }
        }
    }

    /// The listing, line by line.
    public let lines: [String]
    /// The version it is listed at.
    public let version: Int
    /// Each stored enum's raw values, by column ("Goal.kindValue").
    public let rawValues: [String: [String]]

    /// The listing as one text, as committed.
    public var listing: String { lines.joined(separator: "\n") + "\n" }

    /// The SHA-256 of the layout lines, in hex.
    public var fingerprint: String {
        let layout = lines.filter(Self.isLayout).joined(separator: "\n")
        return SHA256.hash(data: Data(layout.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// The layout lines of the models `models` names, and of the columns
    /// `columns` names of others, by model name, each model's line first,
    /// in the listing's order.
    public func layout(ofModels models: Set<String>, columns: [String: Set<String>]) -> [String] {
        var layout: [String] = []
        var model = ""
        for line in lines where Self.isLayout(line) {
            if line.hasPrefix("model ") {
                model = String(line.dropFirst("model ".count))
                if models.contains(model) || columns[model] != nil { layout.append(line) }
            } else if models.contains(model)
                || columns[model]?.contains(Self.name(of: line)) == true
            {
                layout.append(line)
            }
        }
        return layout
    }

    /// The name a model's line under it begins with: a column's, or a
    /// relationship's.
    private static func name(of line: String) -> String {
        String(line.drop { $0 == " " }.prefix { $0 != ":" && $0 != " " })
    }

    /// The shape of `schema` at `version`, noting each model's owner from
    /// `owners` and its natural key from `naturalKeys`, by model name, and
    /// the raw values of `enums`.
    public init(
        schema: Schema, version: Int, owners: [String: Owner] = [:],
        naturalKeys: [String: String] = [:], enums: [StoredEnum] = []
    ) {
        var lines = ["schema version \(version)"]
        for entity in schema.entities.sorted(by: { $0.name < $1.name }) {
            lines +=
                [""]
                + Self.lines(
                    of: entity, owner: owners[entity.name], naturalKey: naturalKeys[entity.name])
        }
        let enumLines = enums.sorted { $0.column < $1.column }.map {
            "enum \($0.column): \($0.rawValues.joined(separator: ", "))"
        }
        if !enumLines.isEmpty { lines += [""] + enumLines }
        self.lines = lines
        self.version = version
        rawValues = Dictionary(enums.map { ($0.column, $0.rawValues) }) { first, _ in first }
    }

    private static func isLayout(_ line: String) -> Bool {
        line.hasPrefix("model ") || (line.hasPrefix("  ") && !line.hasPrefix("  --"))
    }

    private static func lines(
        of entity: Schema.Entity, owner: Owner?, naturalKey: String?
    ) -> [String] {
        var lines = ["model \(entity.name)"]
        if let owner { lines.append("  -- owner: \(owner.rawValue)") }
        if let naturalKey { lines.append("  -- natural key: \(naturalKey)") }
        lines += entity.uniquenessConstraints.map { "  unique: (\($0.joined(separator: ", ")))" }
            .sorted()
        lines += entity.indices.map { "  index: (\($0.joined(separator: ", ")))" }.sorted()
        for relationship in entity.relationships.sorted(by: { $0.name < $1.name }) {
            lines.append("  " + line(of: relationship))
            lines.append("  -- delete rule: \(relationship.deleteRule)")
        }
        lines += entity.attributes.sorted { $0.name < $1.name }.map { "  " + line(of: $0) }
        return lines
    }

    private static func line(of relationship: Schema.Relationship) -> String {
        let link = relationship.inverseName.map { "inverse \($0)" } ?? "one way"
        let count =
            if relationship.isToOneRelationship {
                "to-one, \(link), \(relationship.isOptional ? "optional" : "required")"
            } else {
                "to-many, \(link)"
            }
        return "\(relationship.name) -> \(relationship.destination), \(count)"
    }

    private static func line(of attribute: Schema.Attribute) -> String {
        var type = typeName(attribute.valueType)
        if attribute.isOptional, !type.hasSuffix("?") { type += "?" }
        return "\(attribute.name): \(type)"
    }

    /// `type` as Swift writes it: `Date?`, `[String]`, never a module name.
    private static func typeName(_ type: any Any.Type) -> String {
        String(reflecting: type)
            .replacing(/\b(Swift|Foundation)\./, with: "")
            .replacing(/Optional<(.+)>/) { "\($0.1)?" }
            .replacing(/Array<(.+)>/) { "[\($0.1)]" }
    }
}
