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
        isAvailable = updater != nil
        automaticChecks = updater?.checksAutomatically ?? false
    }

    #if DEBUG
        private init(previewingChecks checksAutomatically: Bool) {
            updater = nil
            isAvailable = true
            automaticChecks = checksAutomatically
        }

        /// Updates as a build that can update itself offers them, for a
        /// preview: a Debug build has none (`init(enabled:)`), and this
        /// checks nothing.
        static func preview(checksAutomatically: Bool = true) -> AppUpdates {
            AppUpdates(previewingChecks: checksAutomatically)
        }
    #endif

    /// Whether this build can update itself.
    let isAvailable: Bool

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

/// Check for Updates…, as a page offers it. Each checks the app's one
/// updater, so any two are the same action: equal, so SwiftUI tells a
/// page's environment unchanged, where a bare closure never compares.
struct CheckForUpdatesAction: Equatable {
    /// Checks now and shows what it finds.
    let check: () -> Void

    static func == (_: Self, _: Self) -> Bool { true }
}

extension EnvironmentValues {
    /// Check for Updates…, where this build can update itself; nil where
    /// it can't. A page only a newer PracticeKit may get past offers it.
    @Entry var checkForUpdates: CheckForUpdatesAction?
}
