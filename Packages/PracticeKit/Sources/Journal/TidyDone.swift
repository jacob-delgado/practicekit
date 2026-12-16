import Foundation
import SwiftData

/// A one-time tidy a journal has had, by name: a change to what it keeps,
/// made when it first opens in the version that needs it, and kept so it
/// is made once.
@Model
final class TidyDone {
    var id = UUID()
    var name = ""

    init(name: String) {
        self.name = name
    }
}

/// Version 23 adds ``TidyDone``.
public enum JournalSchemaV23: VersionedSchema {
    /// 23.0.0.
    public static let versionIdentifier = Schema.Version(23, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV22.models + [TidyDone.self]
    }
}

extension Journal {
    /// Makes `tidy`, named `name`, and keeps that it was made, in one save,
    /// unless this journal has had it already.
    func tidyOnce(named name: String, _ tidy: () throws -> Void) throws {
        try write {
            let had = try context.fetchCount(
                FetchDescriptor<TidyDone>(predicate: #Predicate { $0.name == name }))
            guard had == 0 else { return }
            try tidy()
            context.insert(TidyDone(name: name))
        }
    }
}
