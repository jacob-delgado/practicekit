import AudioEngine
import Foundation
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
        store.save(mine, for: sam)

        // Assert
        #expect(store.rigs(for: sam) == mine)
        #expect(store.rigs(for: UUID()).map(\.name) == Rig.starters.map(\.name))
    }

    @Test func aRestoreAddsMissingRigsAndKeepsNewerOnes() throws {
        // Arrange: Sam's rigs on this Mac; a backup with Sam's and Alex's
        let defaults = try Self.defaults()
        let here = RigStore(defaults: defaults)
        let (sam, alex) = (UUID(), UUID())
        var newer = Rig.starters
        newer[0].name = "Newer"
        here.save(newer, for: sam)
        let elsewhere = RigStore(defaults: try Self.defaults())
        var older = Rig.starters
        older[0].name = "Older"
        elsewhere.save(older, for: sam)
        elsewhere.save(older, for: alex)

        // Act
        let added = here.restore(elsewhere.saved())

        // Assert
        #expect(added == 1)
        #expect(here.rigs(for: sam)[0].name == "Newer")
        #expect(here.rigs(for: alex)[0].name == "Older")
    }

    @Test func aRestoreSkipsWhatIsNotRigs() throws {
        // Arrange
        let store = RigStore(defaults: try Self.defaults())

        // Act
        let added = store.restore(["rigs-x": "not json", "somethingElse": "[]"])

        // Assert
        #expect(added == 0)
        #expect(store.saved().isEmpty)
    }
}
