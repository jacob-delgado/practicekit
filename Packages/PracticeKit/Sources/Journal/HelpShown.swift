import Foundation
import SwiftData

/// A time the coach offered help, and why: "Three misses in a row",
/// "Stuck", "Feeling tense" (docs/design.md, *Coach per step*). With the
/// suggestions taken, it shows which kinds of trouble come up and what was
/// tried for each.
@Model
public final class HelpShown {
    /// The identity.
    public var id = UUID()
    /// Who it was offered to: a ``Person/id``.
    public var personID = UUID()
    /// The session: a ``PracticeSession/id``.
    public var sessionID = UUID()
    /// Why it appeared, as shown.
    public var reason = ""
    /// When it appeared.
    public var at = Date.now

    /// Help offered to `personID` in `sessionID` for `reason` at `date`.
    public init(personID: UUID, sessionID: UUID, reason: String, at date: Date) {
        self.personID = personID
        self.sessionID = sessionID
        self.reason = reason
        at = date
    }
}

/// One time help appeared: why, and the suggestions taken from it. A
/// report carries it as it is.
public struct HelpEpisode: Codable, Equatable, Sendable {
    /// Why it appeared.
    public let reason: String
    /// The suggestions taken, in order.
    public let taken: [String]

    /// Help for `reason`, with `taken` tried.
    public init(reason: String, taken: [String]) {
        self.reason = reason
        self.taken = taken
    }

    /// "Help: Three misses in a row. Tried: Slow down 10 BPM.", or with
    /// nothing taken, "Help: Stuck. Nothing tried."
    public var line: String {
        let tried = taken.isEmpty ? " Nothing tried." : " Tried: \(taken.joined(separator: " "))"
        return "Help: \(reason).\(tried)"
    }
}

/// Version 8: why help appeared.
public enum JournalSchemaV8: VersionedSchema {
    /// 8.0.0.
    public static let versionIdentifier = Schema.Version(8, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV7.models + [HelpShown.self]
    }
}

extension Journal {
    /// Records that help appeared for `reason` in `session`.
    public func recordHelpShown(
        _ reason: String, in session: PracticeSession, for person: Person, at date: Date
    ) throws {
        try write {
            context.insert(
                HelpShown(personID: person.id, sessionID: session.id, reason: reason, at: date))
        }
    }

    /// Each time help appeared in `session`, in order, with the suggestions
    /// taken while it was showing (those taken after it and before the next).
    public func help(in session: PracticeSession) throws -> [HelpEpisode] {
        let id = session.id
        let shown = try context.fetch(
            FetchDescriptor<HelpShown>(
                predicate: #Predicate { $0.sessionID == id }, sortBy: [SortDescriptor(\.at)]))
        let taken = try context.fetch(
            FetchDescriptor<HelpTaken>(
                predicate: #Predicate { $0.sessionID == id }, sortBy: [SortDescriptor(\.at)]))
        return shown.indices.map { index in
            let start = shown[index].at
            let end = index + 1 < shown.count ? shown[index + 1].at : .distantFuture
            return HelpEpisode(
                reason: shown[index].reason,
                taken: taken.filter { $0.at >= start && $0.at < end }.map(\.suggestion))
        }
    }
}
