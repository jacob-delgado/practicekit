import Foundation
import SwiftData

/// A row its parent lists, linked back to it by a link that is never nil:
/// a step's rep, a session's help, a setlist's entry, a rep's rating. On
/// macOS 27.0.x a rollback leaves such a row, inserted by the write it
/// undoes, in its parent's list in hand, where the next save that changes
/// the parent stores it; a fetch of the parent mends the list. So a write
/// rolled back fetches the parent of each row it inserted (the Journal
/// guide, *Writes and reads*).
protocol ChildRow: PersistentModel {
    /// The model of the row that lists it.
    associatedtype Parent: PersistentModel
    /// The row that lists it.
    var parent: Parent { get }
}

extension CardAnswer: ChildRow { var parent: CardReview { review } }
extension GatePartPass: ChildRow { var parent: ScaleProgress { progress } }
extension HelpShown: ChildRow { var parent: PracticeSession { session } }
extension HelpTaken: ChildRow { var parent: PracticeSession { session } }
extension LyricLine: ChildRow { var parent: SongRecord { song } }
extension QuizAnswer: ChildRow { var parent: QuizDay { quizDay } }
extension QuizDayStanding: ChildRow { var parent: QuizDay { quizDay } }
extension RepRecord: ChildRow { var parent: SessionStep { step } }
extension RunThroughRecord: ChildRow { var parent: RepRecord { rep } }
extension ScaleColdRun: ChildRow { var parent: ScaleProgress { progress } }
extension SectionRecord: ChildRow { var parent: SongRecord { song } }
extension SessionStep: ChildRow { var parent: PracticeSession { session } }
extension SetlistEntry: ChildRow { var parent: Setlist { setlist } }
extension SongChord: ChildRow { var parent: SongRecord { song } }
extension TimelineChord: ChildRow { var parent: SongRecord { song } }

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
    /// The fetch of each parent of a row the write under way inserted
    /// (``ChildRow``), once each, but of a parent it inserted too, which
    /// its rollback takes out whole. Read before the rollback: after it, a
    /// rolled-back rating's link to its rep traps on macOS 27.0.x.
    static func parentFetches(ofRowsInsertedIn context: ModelContext) -> [ParentFetch] {
        let inserted = context.insertedModelsArray
        let insertedIDs = Set(inserted.map(\.persistentModelID))
        var fetches: [PersistentIdentifier: ParentFetch] = [:]
        for case let row as any ChildRow in inserted {
            let fetch = ParentFetch(of: row.parent)
            if !insertedIDs.contains(fetch.id) { fetches[fetch.id] = fetch }
        }
        return Array(fetches.values)
    }

    /// The models a row of which a parent lists (``ChildRow``), by name:
    /// those with a link back that is never nil.
    @_spi(JournalInvariants)
    public static var childRowModels: [String] {
        Self.childRows.map { String(describing: $0) }
    }

    /// Every ``ChildRow`` model.
    private static let childRows: [any ChildRow.Type] = [
        CardAnswer.self, GatePartPass.self, HelpShown.self, HelpTaken.self, LyricLine.self,
        QuizAnswer.self, QuizDayStanding.self, RepRecord.self, RunThroughRecord.self,
        ScaleColdRun.self, SectionRecord.self, SessionStep.self, SetlistEntry.self,
        SongChord.self, TimelineChord.self,
    ]
}
