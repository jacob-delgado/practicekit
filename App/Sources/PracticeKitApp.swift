import AudioEngine
import Reports
import SwiftUI
import Tuner

/// The app. Not `@main`: `AppEntry` starts it, so that a preview can start
/// a bare app instead.
struct PracticeKitApp: App {
    @State private var metronome = Self.makeMetronome()
    @State private var tuner = TunerModel(
        source: Self.tunerInput(), pitchOfA: AppSettings.tuningPitchOfA,
        silentReference: Self.isUITest)
    @AppStorage(AppSettings.libraryFolder, store: AppSettings.store) private var libraryFolder = ""
    @AppStorage(AppSettings.tuningPitch, store: AppSettings.store) private var tuningPitch =
        PitchOfA.standard.hertz
    @State private var pedals = PedalsModel()
    @State private var updates = AppUpdates(enabled: !Self.isUITest)

    init() {
        if Self.isUITest { Self.forgetSavedLayouts() }
        #if DEBUG
            UITestQuit.listen()
        #endif
    }

    /// Under UI test, every launch starts from the same layout and settings:
    /// SwiftUI saves column widths and window frames in the app's
    /// preferences, and a width one test left behind would otherwise change
    /// the next test's window.
    private static func forgetSavedLayouts() {
        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys
        where key.hasPrefix("NSSplitView Subview Frames") || key.hasPrefix("NSWindow Frame") {
            defaults.removeObject(forKey: key)
        }
        // Settings a test changed would change the next test's app too.
        // Those in AppSettings.store need nothing: they start empty.
        for key in [
            AppSettings.appearance, AppSettings.stepChime, AppSettings.breakReminder,
            PlayerModel.LoopSetting.leadIn, PlayerModel.LoopSetting.rest,
        ] {
            defaults.removeObject(forKey: key)
        }
    }

    /// Joins what follows who's practicing for the whole app, the
    /// metronome, the pedals and the tuner, to the open library's switch,
    /// as a window or Settings opens on it: from a window or Settings
    /// alike, someone else chosen stops the click, moves the pedals to
    /// theirs and tells the tuner, as the guitar tuned at launch counts
    /// only for whoever tuned it. Joining again changes nothing; the app
    /// keeps each, as the switch holds its parts weakly.
    private func joinAppWideParts() {
        let people = OpenLibrary.current().people
        people.join(metronome)
        people.join(pedals)
        people.join(tuner)
    }

    var body: some Scene {
        WindowGroup {
            // A new library folder chosen in Settings gives the window new
            // models: its songs, journal, people and imports belong to the
            // library. Who's practicing is the library's, one for every
            // window.
            MainWindow(open: .current())
                .id(libraryFolder)
                .environment(tuner)
                .environment(pedals)
                .environment(metronome)
                .onAppear {
                    joinAppWideParts()
                    Appearance.saved.apply()
                    // Mapped pedals work from launch; with none, MIDI waits
                    // until Settings asks for it.
                    if !pedals.map.actions.isEmpty { pedals.start() }
                }
        }
        .defaultWindowPlacement { _, context in
            WindowPlacement(size: Self.firstSize(1200, 800, on: context))
        }
        // The tuner, in every window, tunes to the pitch of A set in
        // Settings › Advanced as soon as it changes.
        .onChange(of: tuningPitch) { tuner.pitchOfA = AppSettings.tuningPitchOfA }
        .commands {
            UpdateCommands(updates: updates)
            // First after New Window, before the library's commands.
            PeopleCommands(people: OpenLibrary.current().people)
            LibraryCommands()
            PlaybackCommands(metronome: metronome)
            GuideCommands()
            RigCommands()
            SessionCommands()
            LearnCommands()
            FindCommand()
        }
        // A report opened for review, in its own window.
        WindowGroup("Review", id: "review", for: URL.self) { $url in
            if let url {
                let library = OpenLibrary.current()
                ReviewView(
                    url: url, people: library.people,
                    checkForUpdates: updates.isAvailable ? { updates.check() } : nil,
                    drafts: ReplyDrafts(inLibrary: library.location.folder))
            }
        }
        Settings {
            let open = OpenLibrary.current()
            SettingsView(
                storage: StorageModel(location: open.location), people: open.people,
                problems: open.problems, pedals: pedals, updates: updates
            )
            .onAppear { joinAppWideParts() }
            .id(libraryFolder)
        }
        // In the Window menu, with Shift-Command-M; Space starts and stops it.
        Window("Metronome", id: "metronome") {
            MetronomeView(model: metronome)
        }
        .keyboardShortcut("m", modifiers: [.command, .shift])
        .defaultWindowPlacement { _, context in
            WindowPlacement(size: Self.firstSize(560, 780, on: context))
        }
        // In the Window menu, with Shift-Command-T.
        Window("Tuner", id: "tuner") {
            TunerView(model: tuner)
        }
        .keyboardShortcut("t", modifiers: [.command, .shift])
        .defaultWindowPlacement { _, context in
            WindowPlacement(size: Self.firstSize(560, 480, on: context))
        }
    }

    /// The click, offline under UI test and at the tempo a test asks for.
    @MainActor
    private static func makeMetronome() -> MetronomeModel {
        let metronome = MetronomeModel(offline: isUITest)
        #if DEBUG
            UITestClick.chooseTempoIfAsked(on: metronome)
        #endif
        return metronome
    }

    /// The microphone or audio interface; a synthesized string under UI test.
    @MainActor
    private static func tunerInput() -> any SampleSource {
        #if DEBUG
            if isUITest {
                return SynthesizedInput(.aString(cents: UITestLibrary.tunerHearsInTune ? 0 : 8))
            }
        #endif
        return LiveInput()
    }

    /// UI tests render the metronome offline: no sound device needed.
    private static var isUITest: Bool {
        #if DEBUG
            UITestLibrary.isActive
        #else
            false
        #endif
    }

    /// Under UI test, the screen to size windows for, so a run on a big
    /// display lays windows out as CI's 1024 by 768 does
    /// (`PRACTICEKIT_UI_TEST_SCREEN=1024x743`, the menu bar left out).
    private static var testScreen: CGSize? {
        #if DEBUG
            let parts = ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_SCREEN"]?
                .split(separator: "x").compactMap { Double($0) }
            if let parts, parts.count == 2 { return CGSize(width: parts[0], height: parts[1]) }
        #endif
        return nil
    }

    /// A window's size the first time it opens: the size it was designed
    /// for, made smaller to fit a small screen. Later openings use the frame
    /// the person left it at.
    static func firstSize(
        _ width: Double, _ height: Double, on context: WindowPlacementContext
    ) -> CGSize {
        let screen = testScreen ?? context.defaultDisplay.visibleRect.size
        return CGSize(
            width: min(width, screen.width * 0.9), height: min(height, screen.height * 0.9))
    }
}
