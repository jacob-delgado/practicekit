import AppKit
import AudioEngine
import Practice
import Tuner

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
    /// The guitar's input (Settings › General › Guitar input), an
    /// `InputChannel`'s raw value: "1" for input 1 of the Mac's sound
    /// input, "1+2" for a stereo pedal in its first two. The tuner, the amp
    /// with its meter and looper, and takes hear it.
    static let guitarInput = "guitarInput"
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
    /// The pitches of A offered: 440 Hz, the standard, and a little either
    /// side of it, as bands and recordings tune.
    static let tuningPitches = 430.0...450.0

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

    @MainActor static var playsStepChime: Bool { flag(stepChime) }
    /// The guitar's input, as Settings › General › Guitar input chose.
    @MainActor static var inputChannel: InputChannel {
        store.string(forKey: guitarInput).flatMap(InputChannel.init(rawValue:)) ?? .first
    }
    @MainActor static var opensOnTunerAtLaunch: Bool { flag(opensOnTuner) }
    /// The pitch of A the app tunes to (``tuningPitch``): the standard
    /// unless changed.
    @MainActor static var tuningPitchOfA: PitchOfA {
        pitchOfA(hertz: store.object(forKey: tuningPitch) as? Double ?? PitchOfA.standard.hertz)
    }

    /// The pitch of A at `hertz` as kept, within the pitches offered.
    static func pitchOfA(hertz: Double) -> PitchOfA {
        PitchOfA(hertz: min(max(hertz, tuningPitches.lowerBound), tuningPitches.upperBound))
    }

    /// The method's rules with the person's choices applied.
    @MainActor static var rules: PracticeRules {
        var rules = PracticeRules()
        rules.takesBreaks = flag(breakReminder)
        return rules
    }

    /// A Boolean setting that is on until turned off.
    @MainActor private static func flag(_ key: String) -> Bool {
        // bool(forKey:) also reads a launch argument's YES or NO.
        store.object(forKey: key) == nil || store.bool(forKey: key)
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

    @MainActor static var saved: Appearance {
        AppSettings.store.string(forKey: AppSettings.appearance).flatMap(Appearance.init)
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
