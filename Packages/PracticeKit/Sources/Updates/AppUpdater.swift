@preconcurrency import Sparkle

/// In-app updates with Sparkle (#60). Sparkle installs only updates signed
/// with the maintainer's EdDSA key; a build whose public key was never
/// filled in (a local or test build) gets no updater at all rather than
/// one that could accept anything.
@MainActor
public final class AppUpdater {
    private let controller: SPUStandardUpdaterController

    /// An updater for a build carrying `publicKey` (the app's SUPublicEDKey),
    /// or nil when the build has none. `startsChecking` false leaves Sparkle
    /// idle, for tests.
    public init?(publicKey: String, startsChecking: Bool = true) {
        let key = publicKey.trimmingCharacters(in: .whitespaces)
        // An unfilled build setting stays as its literal "$(NAME)".
        guard key.count >= 40, !key.hasPrefix("$(") else { return nil }
        controller = SPUStandardUpdaterController(
            startingUpdater: startsChecking, updaterDelegate: nil, userDriverDelegate: nil)
    }

    /// Whether Sparkle checks for updates by itself.
    public var checksAutomatically: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    /// Checks now and shows what it finds.
    public func check() {
        controller.checkForUpdates(nil)
    }
}
