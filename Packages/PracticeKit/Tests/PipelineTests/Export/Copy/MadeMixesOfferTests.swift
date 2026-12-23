import Foundation
import Library
import Pipeline
import Testing

/// Every mix made, the export sheet offers them in Export's place, to
/// send on, as its end does: one song's folder to show in Finder, many
/// songs' to copy into one.
struct MadeMixesOfferTests {
    /// The songs an export is for, as the sheet chose them.
    enum Chosen: Sendable {
        case thisSong
        case allSongs
    }

    /// What the sheet offers in Export's place once every mix is made.
    enum Offered: Sendable {
        case showInFinder
        case copyMixesTo
        case export
    }

    /// Every mix made, the sheet offers them in Export's place, to send
    /// on: one song's folder to show in Finder; many songs', each in its
    /// own song's folder, to copy into one. With any to make, Export.
    @Test(arguments: [
        (Chosen.thisSong, ["Harbor Road"], 12, Offered.showInFinder),
        (.allSongs, ["Harbor Road"], 12, .showInFinder),
        (.allSongs, ["Harbor Road", "Night Drive"], 12, .copyMixesTo),
        (.allSongs, ["Harbor Road", "Night Drive"], 8, .export),
        (.thisSong, ["Harbor Road"], 8, .export),
    ])
    func everyMixMadeIsOfferedToSendOn(
        chosen: Chosen, titles: [String], mixesMade: Int, offered: Offered
    ) async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try titles.map {
            try ExportFixtures.song($0, in: workspace, mixesMade: mixesMade)
        }
        let first = try #require(songs.first)
        let chosenSongs: ExportPlan.Songs =
            chosen == .thisSong ? .chosen(first) : .every(songs)

        // Act
        let plan = await SongExporter.plan(chosenSongs, options: SongExporter.Options())

        // Assert
        let expected: ExportRun.Mixes? =
            switch offered {
            case .showInFinder: .inFolder(SongFolder.mixes(in: first.folder))
            case .copyMixesTo: .ofSongs(.notCopied)
            case .export: nil
            }
        #expect(plan.madeMixes == expected)
    }
}
