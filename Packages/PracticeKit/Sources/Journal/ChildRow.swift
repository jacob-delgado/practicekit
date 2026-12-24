import Foundation
import SwiftData

/// A row its parent holds, linked back to it by a link that is never
/// nil, the parent's list of such rows cascading: a step's rep, a
/// session's help, a setlist's entry, a rep's rating. On macOS 27.0.x a
/// rollback leaves such a row, inserted by the write it undoes, in its
/// parent's list in hand, where the next save that changes the parent
/// stores it; a fetch of the parent mends the list. So a write rolled
/// back fetches the parent of each row it inserted or deleted (the
/// Journal guide, *Writes and reads*).
protocol ChildRow: PersistentModel {
    /// The model of the row that holds it.
    associatedtype Parent: PersistentModel
    /// Its link back to the row that holds it.
    static var parentLink: KeyPath<Self, Parent> { get }
}

extension ChildRow {
    /// The row that holds it.
    var parent: Parent { self[keyPath: Self.parentLink] }
}

extension CardAnswer: ChildRow {
    static var parentLink: KeyPath<CardAnswer, CardReview> { \.review }
}

extension GatePartPass: ChildRow {
    static var parentLink: KeyPath<GatePartPass, ScaleProgress> { \.progress }
}

extension HelpShown: ChildRow {
    static var parentLink: KeyPath<HelpShown, PracticeSession> { \.session }
}

extension HelpTaken: ChildRow {
    static var parentLink: KeyPath<HelpTaken, PracticeSession> { \.session }
}

extension LyricLine: ChildRow {
    static var parentLink: KeyPath<LyricLine, SongRecord> { \.song }
}

extension QuizAnswer: ChildRow {
    static var parentLink: KeyPath<QuizAnswer, QuizDay> { \.quizDay }
}

extension QuizDayStanding: ChildRow {
    static var parentLink: KeyPath<QuizDayStanding, QuizDay> { \.quizDay }
}

extension RepRecord: ChildRow {
    static var parentLink: KeyPath<RepRecord, SessionStep> { \.step }
}

extension RunThroughRecord: ChildRow {
    static var parentLink: KeyPath<RunThroughRecord, RepRecord> { \.rep }
}

extension ScaleColdRun: ChildRow {
    static var parentLink: KeyPath<ScaleColdRun, ScaleProgress> { \.progress }
}

extension SectionRecord: ChildRow {
    static var parentLink: KeyPath<SectionRecord, SongRecord> { \.song }
}

extension SessionStep: ChildRow {
    static var parentLink: KeyPath<SessionStep, PracticeSession> { \.session }
}

extension SetlistEntry: ChildRow {
    static var parentLink: KeyPath<SetlistEntry, Setlist> { \.setlist }
}

extension SongChord: ChildRow {
    static var parentLink: KeyPath<SongChord, SongRecord> { \.song }
}

extension TimelineChord: ChildRow {
    static var parentLink: KeyPath<TimelineChord, SongRecord> { \.song }
}

/// The fetch of a row by its identifier, which mends the lists it holds
/// in hand: on macOS 27.0.x it returns the same instance, without the
/// rows a rollback left in them.
struct ParentFetch {
    /// The row fetched.
    let id: PersistentIdentifier
    /// Fetches it in the context given.
    let fetch: @MainActor (ModelContext) throws -> Void

    /// The fetch of `parent`.
    init<Parent: PersistentModel>(of parent: Parent) {
        let id = parent.persistentModelID
        self.id = id
        fetch = { context in
            var descriptor = FetchDescriptor<Parent>(
                predicate: #Predicate<Parent> { $0.persistentModelID == id })
            descriptor.fetchLimit = 1
            // The fetch alone mends the parent in hand; what it returns
            // is that instance.
            _ = try context.fetch(descriptor)
        }
    }
}

extension Journal {
    /// The fetch of each parent of a row the write under way inserted or
    /// deleted (``ChildRow``), once each, but of a parent it inserted
    /// too, which its rollback takes out whole. Read before the rollback:
    /// after it, a rolled-back rating's link to its rep traps on macOS
    /// 27.0.x, and a row both inserted and deleted is gone.
    static func parentFetches(ofRowsChangedIn context: ModelContext) -> [ParentFetch] {
        let inserted = context.insertedModelsArray
        let insertedIDs = Set(inserted.map(\.persistentModelID))
        var fetches: [PersistentIdentifier: ParentFetch] = [:]
        for case let row as any ChildRow in inserted + context.deletedModelsArray {
            let fetch = ParentFetch(of: row.parent)
            if !insertedIDs.contains(fetch.id) { fetches[fetch.id] = fetch }
        }
        return Array(fetches.values)
    }

    /// Each child row's link back to its parent, named as the shape
    /// listing names it (`RepRecord.step`), and whether the parent's list
    /// of such rows cascades.
    @_spi(JournalInvariants)
    public static var childRowLinks: [(link: String, cascades: Bool)] {
        models.compactMap { model in
            (model as? any ChildRow.Type).map { childRowLink(of: $0) }
        }
    }

    /// `Row`'s link back to its parent, found in the schema by its key
    /// path, and whether the parent's list it is held in cascades.
    private static func childRowLink<Row: ChildRow>(
        of _: Row.Type
    ) -> (link: String, cascades: Bool) {
        let entity = schema.entitiesByName[String(describing: Row.self)]
        let link = entity?.relationships.first { $0.keypath == Row.parentLink as AnyKeyPath }
        let list = link?.inverseName.flatMap {
            schema.entitiesByName[String(describing: Row.Parent.self)]?.relationshipsByName[$0]
        }
        return ("\(Row.self).\(link?.name ?? "unknown")", list?.deleteRule == .cascade)
    }
}
