import AppKit
import Journal

extension Person.Preferences.Appearance {
    /// What Settings calls it.
    var title: String {
        switch self {
        case .system: "Match System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    /// The appearance Settings keeps.
    @MainActor static var saved: Self {
        AppSettings.store.string(forKey: AppSettings.appearance).flatMap(Self.init) ?? .system
    }

    /// Applies the appearance to every window of the app.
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
