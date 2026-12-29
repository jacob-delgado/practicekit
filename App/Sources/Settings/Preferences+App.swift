import AppKit
import Journal
import Tuner

extension Person.Preferences.Appearance {
    /// What Settings calls it.
    var title: String {
        switch self {
        case .system: "Match System"
        case .light: "Light"
        case .dark: "Dark"
        }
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

extension PreferencesModel {
    /// The pitch of A the person practicing tunes to, within the pitches
    /// offered: the tuner, the app's own notes and Match Your Tuner
    /// follow it.
    var pitchOfA: PitchOfA {
        PitchOfA(
            hertz: min(max(pitchOfAHertz, PitchOfA.offered.lowerBound), PitchOfA.offered.upperBound)
        )
    }
}
