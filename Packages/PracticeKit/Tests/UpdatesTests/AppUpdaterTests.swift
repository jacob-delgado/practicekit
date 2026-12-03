import Testing
import Updates

@MainActor
struct AppUpdaterTests {
    @Test(arguments: ["", "   ", "$(SPARKLE_PUBLIC_KEY)"])
    func aBuildWithoutTheSigningKeyCannotUpdate(key: String) {
        // Act: a local or test build, whose key was never filled in
        let updater = AppUpdater(publicKey: key)

        // Assert: no updater, so nothing unsigned can ever be installed
        #expect(updater == nil)
    }

    @Test func aBuildWithTheKeyCanUpdate() {
        // Act: a key in the shape Sparkle's generate_keys prints
        let updater = AppUpdater(
            publicKey: "pfIShU4dEXqPd5ObYNfDBiQWcXozk7estwzTnF9BamQ=", startsChecking: false)

        // Assert
        #expect(updater != nil)
    }
}
