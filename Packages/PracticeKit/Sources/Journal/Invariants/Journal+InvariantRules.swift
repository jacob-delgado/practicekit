import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// Every rule ``invariantViolations()`` checks, each with a line in
    /// `docs/data-model.md`, *Rules a journal keeps*.
    static var invariantRules: [InvariantRule] {
        keyRules + positionRules + oneWayLinks.map(linkRule) + sessionFaceRules + itemFaceRules
            + replyFaceRules + songFaceRules + chordRules + sectionRules + dayRules + summaryRules
            + quizRules
            + [commentSessionRule, importingSongRule, allFourRigsRule]
    }

    /// The natural keys the listing notes, by model.
    static var naturalKeys: [String: String] {
        Dictionary(
            invariantRules.flatMap(\.keys).map { ($0.model, $0.columns) },
            uniquingKeysWith: { first, _ in first })
    }

    private static var keyRules: [InvariantRule] {
        [
            .key(Person.self, "(id)") { [$0.id] },
            .key(RemovedPerson.self, "(id)") { [$0.id] },
            .key(SongRecord.self, "(id)") { [$0.id] },
            .key(SectionRecord.self, "(id)") { [$0.id] },
            .key(TimelineChord.self, "(song, timeSeconds)") {
                [$0.song.persistentModelID, $0.timeSeconds]
            },
            .key(SongProgress.self, "(person, song)") {
                [$0.person.persistentModelID, $0.song.persistentModelID]
            },
            .key(SongSetup.self, "(person, song)") {
                [$0.person.persistentModelID, $0.song.persistentModelID]
            },
            .key(StemStrip.self, "(setup, stemValue)") {
                [$0.setup.persistentModelID, $0.stemValue]
            },
            .key(ChordShapeChoice.self, "(setup, chordSymbol)") {
                [$0.setup.persistentModelID, $0.chordSymbol]
            },
            .key(SectionRig.self, "(setup, section)") {
                [$0.setup.persistentModelID, $0.section.persistentModelID]
            },
            .key(SavedRig.self, "(person, slotValue)") {
                [$0.person.persistentModelID, $0.slotValue]
            },
            .key(TakeRecord.self, "(id)") { [$0.id] },
            .key(CardReview.self, "(person, cardID)") { [$0.person.persistentModelID, $0.cardID] },
            .key(ScaleProgress.self, "(person, scaleID)") {
                [$0.person.persistentModelID, $0.scaleID]
            },
            .key(QuizDay.self, "(person, dayValue)") {
                [$0.person.persistentModelID, $0.dayValue]
            },
            .key(LessonDay.self, "(person, dayValue)") {
                [$0.person.persistentModelID, $0.dayValue]
            },
            .key(TheoryLessonDone.self, "(person, lessonID)") {
                [$0.person.persistentModelID, $0.lessonID]
            },
            .key(RunThroughRecord.self, "(rep)") { [$0.rep.persistentModelID] },
            replyItemKey,
        ]
    }

    /// A reply's item is held as a comment or a suggestion, or taken back,
    /// one row for each person and item.
    private static var replyItemKey: InvariantRule {
        let columns = "(person, replyItemID), across the three"
        return InvariantRule(
            name: "key reply item (person, replyItemID)",
            keys: ["ReportComment", "ReportSuggestion", "TakenBackReplyItem"].map {
                InvariantRule.NaturalKey(model: $0, columns: columns)
            }
        ) { context in
            let comments = try context.fetch(FetchDescriptor<ReportComment>()).map {
                [$0.person.persistentModelID, $0.replyItemID] as [AnyHashable]
            }
            let suggestions = try context.fetch(FetchDescriptor<ReportSuggestion>()).map {
                [$0.person.persistentModelID, $0.replyItemID] as [AnyHashable]
            }
            let takenBack = try context.fetch(FetchDescriptor<TakenBackReplyItem>()).map {
                [$0.person.persistentModelID, $0.replyItemID] as [AnyHashable]
            }
            return InvariantRule.sharing(comments + suggestions + takenBack)
        }
    }

    private static var positionRules: [InvariantRule] {
        var steps = InvariantRule.positions(
            "order", of: SessionStep.self, in: { $0.session.persistentModelID }, at: \.order)
        steps.keys = [InvariantRule.NaturalKey(model: "SessionStep", columns: "(session, order)")]
        var chords = InvariantRule.positions(
            "position", of: SongChord.self, in: { $0.song.persistentModelID }, at: \.position)
        chords.keys = [InvariantRule.NaturalKey(model: "SongChord", columns: "(song, position)")]
        var lyrics = InvariantRule.positions(
            "position", of: LyricLine.self, in: { $0.song.persistentModelID }, at: \.position)
        lyrics.keys = [InvariantRule.NaturalKey(model: "LyricLine", columns: "(song, position)")]
        return [
            steps,
            chords,
            lyrics,
            .positions(
                "position", of: SetlistEntry.self, in: { $0.setlist.persistentModelID },
                at: \.position),
            .positions(
                "order", of: QuizAnswer.self, in: { $0.quizDay.persistentModelID }, at: \.order),
        ]
    }

    /// A person's rigs are none, or one in each of A to D: the first
    /// change keeps all four. Checked against A to D written out, not
    /// `RigSlot.allCases`, so a slot added must change this rule too.
    private static var allFourRigsRule: InvariantRule {
        InvariantRule(name: "rigs SavedRig A to D") { context in
            let aToD = [RigSlot.rigA, .rigB, .rigC, .rigD].map(\.rawValue)
            let rigs = try context.fetch(FetchDescriptor<SavedRig>())
            return Dictionary(grouping: rigs) { $0.person.persistentModelID }.values
                .filter { $0.map(\.slotValue).sorted() != aToD }
                .reduce(0) { $0 + $1.count }
        }
    }

    /// A comment about a session of this journal is about one of its
    /// person's; a session it names may be in another journal alone.
    private static var commentSessionRule: InvariantRule {
        InvariantRule(name: "person ReportComment.aboutSessionID") { context in
            let comments = try context.fetch(
                FetchDescriptor<ReportComment>(predicate: #Predicate { $0.aboutSessionID != nil }))
            let sessionIDs = comments.compactMap(\.aboutSessionID)
            let sessions = try context.fetch(
                FetchDescriptor<PracticeSession>(
                    predicate: #Predicate { sessionIDs.contains($0.id) }))
            let people = Dictionary(
                sessions.map { ($0.id, $0.person.persistentModelID) },
                uniquingKeysWith: { first, _ in first })
            return comments.count { comment in
                guard let session = comment.aboutSessionID, let person = people[session] else {
                    return false
                }
                return person != comment.person.persistentModelID
            }
        }
    }

    /// No history names a song still importing: only a ready song is
    /// listed, and so practiced. One importing is named by nothing, so
    /// its import can be abandoned.
    private static var importingSongRule: InvariantRule {
        InvariantRule(name: "state SongRecord importing") { context in
            let importing = SongRecord.State.Kind.importing.rawValue
            let songs = try context.fetchIdentifiers(
                FetchDescriptor<SongRecord>(predicate: #Predicate { $0.stateValue == importing }))
            guard !songs.isEmpty else { return 0 }
            return try oneWayLinks.filter { $0.parent == "SongRecord" }
                .reduce(0) { $0 + (try $1.rowsNaming(context, songs)) }
        }
    }

    /// Each row of `link` names a parent that is there.
    private static func linkRule(_ link: OneWayLink) -> InvariantRule {
        InvariantRule(name: "link \(link.model).\(link.link)", brokenRows: link.danglingRows)
    }
}
