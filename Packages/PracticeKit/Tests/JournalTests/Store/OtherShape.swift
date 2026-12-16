import Foundation
import SwiftData

/// A store of another shape than the journal's, holding one tune.
enum OtherShape {
    @Model final class Tune {
        var title = ""
        init() {}
    }

    private static let schema = Schema([Tune.self])

    /// Writes a store holding one tune as `folder`'s `journal.store`.
    static func writeStore(in folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let context = ModelContext(try container(in: folder, allowsSave: true))
        context.insert(Tune())
        try context.save()
    }

    /// How many tunes `folder`'s store holds, read as this shape,
    /// read-only: a store migrated to the journal's shape would hold none,
    /// or fail.
    static func tunes(in folder: URL) throws -> Int {
        try ModelContext(try container(in: folder, allowsSave: false)).fetchCount(
            FetchDescriptor<Tune>())
    }

    private static func container(in folder: URL, allowsSave: Bool) throws -> ModelContainer {
        try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(
                schema: schema, url: folder.appending(path: "journal.store"),
                allowsSave: allowsSave, cloudKitDatabase: .none))
    }
}
