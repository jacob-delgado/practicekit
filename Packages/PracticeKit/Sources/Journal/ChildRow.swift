import Foundation
import SwiftData

/// A row its parent holds, linked back to it by a link that is never
/// nil, the parent's list of such rows cascading: a step's rep, a
/// session's help, a setlist's entry, a rep's rating. On macOS 27.0.x a
/// rollback leaves such a row, inserted by the write it undoes, in its
/// parent's list in hand, in no context (a rep's rating: another
/// instance, in this one), where the next save that changes the parent
/// stores it, or is refused for it; a fetch of the parent mends the
/// list. So a write rolled back fetches the parent of each row it
/// inserted or deleted, and checks its rows of that kind after (the
/// Journal guide, *Writes and reads*).
protocol ChildRow: PersistentModel {
    /// The model of the row that holds it.
    associatedtype Parent: PersistentModel
    /// Its link back to the row that holds it.
    static var parentLink: KeyPath<Self, Parent> { get }
    /// The rows of its kind `parent` holds, as held in hand.
    static func rows(heldBy parent: Parent) -> [Self]
}

extension ChildRow {
    /// The row that holds it.
    var parent: Parent { self[keyPath: Self.parentLink] }
}

extension CardAnswer: ChildRow {
    static var parentLink: KeyPath<CardAnswer, CardReview> { \.review }
    static func rows(heldBy review: CardReview) -> [CardAnswer] { review.answers ?? [] }
}

extension GatePartPass: ChildRow {
    static var parentLink: KeyPath<GatePartPass, ScaleProgress> { \.progress }
    static func rows(heldBy progress: ScaleProgress) -> [GatePartPass] { progress.passes ?? [] }
}

extension HelpShown: ChildRow {
    static var parentLink: KeyPath<HelpShown, PracticeSession> { \.session }
    static func rows(heldBy session: PracticeSession) -> [HelpShown] { session.helpShown ?? [] }
}

extension HelpTaken: ChildRow {
    static var parentLink: KeyPath<HelpTaken, PracticeSession> { \.session }
    static func rows(heldBy session: PracticeSession) -> [HelpTaken] { session.helpTaken ?? [] }
}

extension LyricLine: ChildRow {
    static var parentLink: KeyPath<LyricLine, SongRecord> { \.song }
    static func rows(heldBy song: SongRecord) -> [LyricLine] { song.lyricLines ?? [] }
}

extension QuizAnswer: ChildRow {
    static var parentLink: KeyPath<QuizAnswer, QuizDay> { \.quizDay }
    static func rows(heldBy quizDay: QuizDay) -> [QuizAnswer] { quizDay.answers ?? [] }
}

extension QuizDayStanding: ChildRow {
    static var parentLink: KeyPath<QuizDayStanding, QuizDay> { \.quizDay }
    static func rows(heldBy quizDay: QuizDay) -> [QuizDayStanding] { quizDay.standings ?? [] }
}

extension RepRecord: ChildRow {
    static var parentLink: KeyPath<RepRecord, SessionStep> { \.step }
    static func rows(heldBy step: SessionStep) -> [RepRecord] { step.reps ?? [] }
}

extension RunThroughRecord: ChildRow {
    static var parentLink: KeyPath<RunThroughRecord, RepRecord> { \.rep }
    static func rows(heldBy rep: RepRecord) -> [RunThroughRecord] {
        rep.runThrough.map { [$0] } ?? []
    }
}

extension ScaleColdRun: ChildRow {
    static var parentLink: KeyPath<ScaleColdRun, ScaleProgress> { \.progress }
    static func rows(heldBy progress: ScaleProgress) -> [ScaleColdRun] { progress.coldRuns ?? [] }
}

extension SectionRecord: ChildRow {
    static var parentLink: KeyPath<SectionRecord, SongRecord> { \.song }
    static func rows(heldBy song: SongRecord) -> [SectionRecord] { song.sections ?? [] }
}

extension SessionStep: ChildRow {
    static var parentLink: KeyPath<SessionStep, PracticeSession> { \.session }
    static func rows(heldBy session: PracticeSession) -> [SessionStep] { session.steps ?? [] }
}

extension SetlistEntry: ChildRow {
    static var parentLink: KeyPath<SetlistEntry, Setlist> { \.setlist }
    static func rows(heldBy setlist: Setlist) -> [SetlistEntry] { setlist.entries ?? [] }
}

extension SongChord: ChildRow {
    static var parentLink: KeyPath<SongChord, SongRecord> { \.song }
    static func rows(heldBy song: SongRecord) -> [SongChord] { song.chords ?? [] }
}

extension TimelineChord: ChildRow {
    static var parentLink: KeyPath<TimelineChord, SongRecord> { \.song }
    static func rows(heldBy song: SongRecord) -> [TimelineChord] { song.timeline ?? [] }
}

/// The parent of a row a write inserted or deleted, read before the
/// write is rolled back, and the fetch that mends it after.
@MainActor
struct HeldParent {
    /// The parent's identity and the kind of row it holds: one fetch
    /// and one check for each.
    struct Key: Hashable {
        let parent: PersistentIdentifier
        let rows: ObjectIdentifier
    }

    let key: Key
    /// Fetches the parent, then says whether that mended the one in
    /// hand: the fetch returned it, and its rows of the kind are all
    /// saved ones, with none the rollback undid among them.
    let mend: @MainActor (ModelContext) throws -> Bool

    /// The parent of `row`, read now.
    init<Row: ChildRow>(of row: Row) {
        let parent = row.parent
        let id = parent.persistentModelID
        key = Key(parent: id, rows: ObjectIdentifier(Row.self))
        mend = { context in
            var descriptor = FetchDescriptor<Row.Parent>(
                predicate: #Predicate<Row.Parent> { $0.persistentModelID == id })
            descriptor.fetchLimit = 1
            // A parent gone from the store holds nothing to mend.
            guard let fetched = try context.fetch(descriptor).first else { return true }
            return fetched === parent
                && Row.rows(heldBy: parent).allSatisfy {
                    $0.modelContext != nil && $0.persistentModelID.storeIdentifier != nil
                }
        }
    }
}

extension Journal {
    /// The parent of each row the write under way inserted or deleted
    /// (``ChildRow``), but a parent it inserted too, which its rollback
    /// takes out whole. Read before the rollback: after it, a rolled-back
    /// rating's link to its rep traps on macOS 27.0.x, and a row both
    /// inserted and deleted is gone.
    static func heldParents(ofRowsChangedIn context: ModelContext) -> [HeldParent] {
        let inserted = context.insertedModelsArray
        let insertedIDs = Set(inserted.map(\.persistentModelID))
        var parents: [HeldParent.Key: HeldParent] = [:]
        for case let row as any ChildRow in inserted + context.deletedModelsArray {
            let parent = HeldParent(of: row)
            if !insertedIDs.contains(parent.key.parent) { parents[parent.key] = parent }
        }
        return Array(parents.values)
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
