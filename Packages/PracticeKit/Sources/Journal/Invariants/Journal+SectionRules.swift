import Foundation
import SwiftData

/// The rules of the rows that name a section: each names one of the song
/// it is about.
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
            ) { ($0.coveredSection, $0.step.playedSong) },
            ofItsSong("RunThroughRecord.part", RunThroughRecord.self, #Predicate { $0.part != nil })
            {
                ($0.part, $0.rep.step.playedSong)
            },
            ofItsSong(
                "RunThroughRecord.slippedPart", RunThroughRecord.self,
                #Predicate { $0.slippedPart != nil }
            ) { ($0.slippedPart, $0.rep.step.playedSong) },
        ]
    }

    /// Each row of `Model` `naming` a section names one of the song it is
    /// about, as `pair` reads the two.
    private static func ofItsSong<Model: PersistentModel>(
        _ link: String, _: Model.Type, _ naming: Predicate<Model>,
        _ pair: @escaping @MainActor (Model) -> (SectionRecord?, SongRecord?)
    ) -> InvariantRule {
        InvariantRule(name: "song \(link)", walksRows: true) { context in
            try context.fetch(FetchDescriptor(predicate: naming)).count { row in
                let (section, song) = pair(row)
                return section?.song.persistentModelID != song?.persistentModelID
            }
        }
    }
}
