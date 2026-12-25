import Foundation
import SwiftData

/// The rules of the rows that name a section: each names one of the song
/// it is about. A rep's and a run through's are about the song their step
/// plays, while it plays one: a review moved to another song once its runs
/// were played is left on no song (``Journal/change(stepAt:of:to:)``), and
/// its runs keep the parts they were played over.
extension Journal {
    static var sectionRules: [InvariantRule] {
        [
            ofItsSong(
                "SessionStep.itemSection", SessionStep.self, #Predicate { $0.itemSection != nil }
            ) {
                ($0.itemSection, $0.session.song)
            },
            ofItsSong(
                "RepRecord.coveredSection", RepRecord.self, #Predicate { $0.coveredSection != nil }
            ) { rep in rep.step.playedSong.map { (rep.coveredSection, $0) } },
            ofItsSong("RunThroughRecord.part", RunThroughRecord.self, #Predicate { $0.part != nil })
            { run in
                run.rep.step.playedSong.map { (run.part, $0) }
            },
            ofItsSong(
                "RunThroughRecord.slippedPart", RunThroughRecord.self,
                #Predicate { $0.slippedPart != nil }
            ) { run in run.rep.step.playedSong.map { (run.slippedPart, $0) } },
            ofItsSong("SectionRig.section", SectionRig.self, #Predicate { _ in true }) {
                ($0.section, $0.setup.song)
            },
            .face("section", of: SectionRig.self, [#Predicate { $0.section.retiredAt != nil }]),
        ]
    }

    /// Each row of `Model` `naming` a section names one of the song it is
    /// about, as `pair` reads the two; nil for a row about no song.
    private static func ofItsSong<Model: PersistentModel>(
        _ link: String, _: Model.Type, _ naming: Predicate<Model>,
        _ pair: @escaping @MainActor (Model) -> (SectionRecord?, SongRecord?)?
    ) -> InvariantRule {
        InvariantRule(name: "song \(link)", walksRows: true) { context in
            try context.fetch(FetchDescriptor(predicate: naming)).count { row in
                guard let (section, song) = pair(row) else { return false }
                return section?.song.persistentModelID != song?.persistentModelID
            }
        }
    }
}
