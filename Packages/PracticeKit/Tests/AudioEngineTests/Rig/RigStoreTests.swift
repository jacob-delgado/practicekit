import AudioEngine
import Foundation
import PracticeVocabulary
import Testing

struct RigStoreTests {
    private static func defaults() throws -> UserDefaults {
        let name = "RigStoreTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func aPersonWithNoSavedRigsGetsTheStarters() throws {
        // Arrange
        let store = RigStore(defaults: try Self.defaults())

        // Act
        let rigs = store.rigs(for: UUID())

        // Assert: the starters (fresh ones, so compared by name)
        #expect(rigs.map(\.name) == Rig.starters.map(\.name))
    }

    @Test func eachPersonKeepsTheirOwnRigs() throws {
        // Arrange
        let store = RigStore(defaults: try Self.defaults())
        let sam = UUID()
        var mine = Rig.starters
        mine[0].name = "Sam's Clean"

        // Act
        try store.save(mine, for: sam)

        // Assert
        #expect(store.rigs(for: sam) == mine)
        #expect(store.rigs(for: UUID()).map(\.name) == Rig.starters.map(\.name))
    }

    @Test func aPersonForgottenLeavesNoRigsBehindAndOthersKeepTheirs() throws {
        // Arrange: Sam's and Alex's own rigs
        let defaults = try Self.defaults()
        let store = RigStore(defaults: defaults)
        let (sam, alex) = (UUID(), UUID())
        var samsRigs = Rig.starters
        samsRigs[0].name = "Sam's Clean"
        var alexsRigs = Rig.starters
        alexsRigs[0].name = "Alex's Clean"
        try store.save(samsRigs, for: sam)
        try store.save(alexsRigs, for: alex)

        // Act
        store.forget(sam)

        // Assert: Sam back to the starters; Alex's kept
        #expect(store.rigs(for: sam).map(\.name) == Rig.starters.map(\.name))
        #expect(store.rigs(for: alex) == alexsRigs)
    }

    @Test func savedRigsThatAreNotFourAreReadAsTheStarters() throws {
        // Arrange: settings holding an empty list for someone
        let defaults = try Self.defaults()
        let sam = UUID()
        defaults.set(Data("[]".utf8), forKey: "rigs-\(sam.uuidString)")

        // Act
        let rigs = RigStore(defaults: defaults).rigs(for: sam)

        // Assert: slots A to D always exist
        #expect(rigs.count == 4)
    }

    @Test func rigsThatCantBeSavedLeaveTheSavedOnesAlone() throws {
        // Arrange: Sam's rigs saved, then a knob that is no number
        let store = RigStore(defaults: try Self.defaults())
        let sam = UUID()
        var mine = Rig.starters
        mine[0].name = "Sam's Clean"
        try store.save(mine, for: sam)
        var broken = mine
        broken[1].drive.drive = .nan

        // Act
        #expect(throws: (any Error).self) { try store.save(broken, for: sam) }

        // Assert
        #expect(store.rigs(for: sam) == mine)
    }
}
