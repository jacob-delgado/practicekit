import AppKit
import Practice

/// The app's own settings. Settings that are not per person live in
/// `UserDefaults`, not the journal (docs/design.md, *Data model*).
enum AppSettings {
    /// ``Appearance`` raw value.
    static let appearance = "appearance"
    /// Whether a session chimes when a step's time is up.
    static let stepChime = "playsStepChime"
    /// Whether a long session plans a break.
    static let breakReminder = "plansBreaks"
    /// The library folder's path; empty for ~/Music/PracticeKit.
    static let libraryFolder = "libraryFolder"

    static var playsStepChime: Bool { flag(stepChime) }

    /// The method's rules with the person's choices applied.
    static var rules: PracticeRules {
        var rules = PracticeRules()
        rules.takesBreaks = flag(breakReminder)
        return rules
    }

    /// A Boolean setting that is on until turned off.
    private static func flag(_ key: String) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? true
    }
}

/// Light, Dark, or following the system, for every window.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: Self { self }

    var title: String {
        switch self {
        case .system: "Match System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    static var saved: Appearance {
        UserDefaults.standard.string(forKey: AppSettings.appearance).flatMap(Appearance.init)
            ?? .system
    }

    /// Applies the appearance to the whole app.
    @MainActor
    func apply() {
        NSApp?.appearance =
            switch self {
            case .system: nil
            case .light: NSAppearance(named: .aqua)
            case .dark: NSAppearance(named: .darkAqua)
            }
    }
}
