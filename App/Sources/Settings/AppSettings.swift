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
    /// Whether the first window opens on the tuner.
    static let opensOnTuner = "opensOnTuner"
    /// The library folder's path; empty for ~/Music/PracticeKit.
    static let libraryFolder = "libraryFolder"
    /// The song's volume against the guitar, kept from song to song.
    static let songVolume = "songVolume"
    /// The input to record from: 0 for input 1 of the Mac's sound input.
    static let recordingInput = "recordingInput"
    /// The Settings pane last shown, which Settings opens on again.
    static let settingsPane = "settingsPane"
    /// Today's second sittings waiting, by person (``SecondSittings``).
    static let secondSittings = "secondSittings"

    /// Where the settings kept here are: the app's own, or a UI test's or
    /// a preview's own (``UserDefaults/uiTests``, ``UserDefaults/previews``),
    /// so neither a test nor a click in a live preview changes the
    /// person's.
    @MainActor static let store: UserDefaults = {
        #if DEBUG
            if UITestLibrary.isActive { return .uiTests }
            if AppEntry.hostsPreviews { return .previews }
        #endif
        return .standard
    }()

    static var playsStepChime: Bool { flag(stepChime) }
    @MainActor static var opensOnTunerAtLaunch: Bool { flag(opensOnTuner, in: store) }

    /// The method's rules with the person's choices applied.
    static var rules: PracticeRules {
        var rules = PracticeRules()
        rules.takesBreaks = flag(breakReminder)
        return rules
    }

    /// A Boolean setting in `defaults` that is on until turned off.
    private static func flag(_ key: String, in defaults: UserDefaults = .standard) -> Bool {
        // bool(forKey:) also reads a launch argument's YES or NO.
        defaults.object(forKey: key) == nil || defaults.bool(forKey: key)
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
