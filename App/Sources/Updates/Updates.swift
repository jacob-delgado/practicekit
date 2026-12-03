import SwiftUI
import Updates

/// In-app updates (#60): "Check for Updates…" in the app menu and automatic
/// checks against the appcast, through the package's AppUpdater. A build
/// without the maintainer's public key (local, test) has updates off.
@MainActor
@Observable
final class AppUpdates {
    @ObservationIgnored private let updater: AppUpdater?

    init(enabled: Bool) {
        let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? ""
        updater = enabled ? AppUpdater(publicKey: key) : nil
        automaticChecks = updater?.checksAutomatically ?? false
    }

    /// Whether this build can update itself.
    var isAvailable: Bool { updater != nil }

    /// Whether PracticeKit checks for updates by itself.
    var automaticChecks: Bool {
        didSet { updater?.checksAutomatically = automaticChecks }
    }

    /// Checks now and shows what it finds.
    func check() {
        updater?.check()
    }
}

/// "Check for Updates…" under About in the app menu, where Mac apps keep it.
struct UpdateCommands: Commands {
    let updates: AppUpdates

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { updates.check() }
                .disabled(!updates.isAvailable)
        }
    }
}
