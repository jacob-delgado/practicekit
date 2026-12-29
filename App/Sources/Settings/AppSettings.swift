import AppKit
import AudioEngine
import Practice
import PracticeVocabulary
import Tuner

/// The Mac's own settings, kept in `UserDefaults`: the library's place,
/// import's housekeeping, windows' state. Each person's are in the
/// journal (`PreferencesModel`; docs/design.md, *Data model*).
enum AppSettings {
    /// The library folder's path; empty for ~/Music/PracticeKit.
    static let libraryFolder = "libraryFolder"
    /// Whether this Mac stays awake while songs import (Settings ›
    /// Library).
    static let importKeepsMacAwake = "importKeepsMacAwake"
    /// Whether an import that ends while PracticeKit is in the background
    /// says so in a notification.
    static let importNotifiesWhenReady = "importNotifiesWhenReady"
    /// Whether a person is asked, the first time they're chosen, about
    /// looking things up online: off under UI test but in a test of it
    /// (`-asksAboutOnlineLookups YES`).
    static let asksAboutOnlineLookups = "asksAboutOnlineLookups"
    /// The Settings pane last shown, which Settings opens on again.
    static let settingsPane = "settingsPane"
    /// Today's second sittings waiting, by person (``SecondSittings``).
    static let secondSittings = "secondSittings"
    /// Whether the sidebar's Trash section is unfolded.
    static let showsTrash = "showsTrash"

    /// Where the settings kept here are: the app's own, or a UI test's or
    /// a preview's own (``UserDefaults/uiTests``, ``UserDefaults/previews``),
    /// so each test starts from the defaults and a click in a live preview
    /// stays in the preview.
    @MainActor static let store: UserDefaults = {
        #if DEBUG
            if UITestLibrary.isActive { return .uiTests }
            if AppEntry.hostsPreviews { return .previews }
        #endif
        return .standard
    }()
}
