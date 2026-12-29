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
    /// The song's volume against the guitar, kept from song to song.
    static let songVolume = "songVolume"
    /// The Settings pane last shown, which Settings opens on again.
    static let settingsPane = "settingsPane"
    /// Today's second sittings waiting, by person (``SecondSittings``).
    static let secondSittings = "secondSittings"
    /// Whether the journal shows what its block's weeks show.
    static let showsBlockKey = "showsBlockKey"
    /// Whether Play's looper is open.
    static let showsLooper = "showsLooper"
    /// Whether the sidebar's Trash section is unfolded.
    static let showsTrash = "showsTrash"
    /// The pitch of A the app tunes to, in hertz (Settings › Advanced ›
    /// Tune to): the tuner, every note it plucks and songs with Match Your
    /// Tuner on follow it; exported mixes are tuned to A = 440 Hz.
    static let tuningPitch = "tuningPitch"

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

    /// The pitch of A the app tunes to (``tuningPitch``): the standard
    /// unless changed.
    @MainActor static var tuningPitchOfA: PitchOfA {
        pitchOfA(hertz: store.object(forKey: tuningPitch) as? Double ?? PitchOfA.standard.hertz)
    }

    /// The pitch of A at `hertz` as kept, within the pitches offered.
    static func pitchOfA(hertz: Double) -> PitchOfA {
        PitchOfA(hertz: min(max(hertz, PitchOfA.offered.lowerBound), PitchOfA.offered.upperBound))
    }
}
