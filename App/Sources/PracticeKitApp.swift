import AudioEngine
import Pipeline
import PracticeVocabulary
import Reports
import SwiftUI
import Tuner

/// The app. Not `@main`: `AppEntry` starts it, so that a preview can start
/// a bare app instead.
struct PracticeKitApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var metronome: MetronomeModel
    @State private var tuner: TunerModel
    @AppStorage(AppSettings.libraryFolder, store: AppSettings.store) private var libraryFolder = ""
    @AppStorage(AppSettings.tuningPitch, store: AppSettings.store) private var tuningPitch =
        PitchOfA.standard.hertz
    @AppStorage(AppSettings.guitarInput, store: AppSettings.store) private var guitarInput =
        InputChannel.first
    @State private var pedals: PedalsModel
    /// The sound input chosen in System Settings, read again as it
    /// changes: the Tuner, Play and Settings offer its inputs.
    @State private var macInput = MacInput.forApp()
    /// The app's journal, open or not, for every window, Settings and the
    /// menu bar.
    @State private var host: JournalHost
    @State private var updates = AppUpdates(enabled: !Self.isUITest)
    /// The separation model, one for every window: one download, which
    /// Pause in any window pauses, and one model loaded.
    @State private var separation = Self.makeSeparationModel()

    init() {
        #if DEBUG
            UITestLayouts.forgetUnlessRelaunched()
            UITestQuit.listen()
            UITestFieldHelper.showIfAsked()
        #endif
        let metronome = Self.makeMetronome()
        let tuner = TunerModel(
            source: Self.tunerInput(), pitchOfA: AppSettings.tuningPitchOfA,
            silentReference: Self.isUITest, hearsItsReference: Self.tunerHearsItsReference())
        let pedals = PedalsModel()
        _metronome = State(initialValue: metronome)
        _tuner = State(initialValue: tuner)
        _pedals = State(initialValue: pedals)
        // What follows who's practicing for the whole app joins each
        // journal's people as it opens: someone else chosen, in a window
        // or Settings alike, stops the click, moves the pedals to theirs
        // and tells the tuner, as the guitar tuned at launch counts only
        // for whoever tuned it. The app keeps each, as the switch holds its
        // parts weakly.
        _host = State(initialValue: JournalHost(appWideParts: [metronome, pedals, tuner]))
    }

    var body: some Scene {
        // Named, so the frame and column widths SwiftUI keeps under the
        // scene's name outlast a change to the window's modifiers: unnamed,
        // the name is the content's type.
        WindowGroup(id: "main") {
            // Each journal opened gives the window new models, and so does
            // a new library folder chosen in Settings, which opens the
            // journal kept in it. Who's practicing is the journal's, one
            // for every window.
            WhileJournalOpen(host: host, updates: updates) { opened in
                MainWindow(
                    open: .current(), journal: opened,
                    trash: SongTrash(journal: opened.journal, host: host), separation: separation)
            }
            .modifier(StartedFreshAlert(host: host))
            .environment(tuner)
            .environment(pedals)
            .environment(metronome)
            .environment(macInput)
            .onAppear {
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
        // A tuner listening hears the input chosen in Settings at once.
        .onChange(of: guitarInput) { tuner.inputChannelChanged() }
        .onChange(of: libraryFolder) { host.libraryChanged() }
        .commands {
            UpdateCommands(updates: updates)
            // First after New Window, before the library's commands.
            PeopleCommands(people: host.opened?.people)
            LibraryCommands(
                journal: host.opened,
                checkForUpdates: updates.isAvailable ? { updates.check() } : nil)
            PlaybackCommands(metronome: metronome)
            GuideCommands()
            RigCommands()
            SessionCommands()
            LearnCommands()
            AnswerCommands()
            FindCommand()
            SendReplyCommand()
        }
        // A report opened for review, in its own window.
        WindowGroup("Review", id: "review", for: URL.self) { $url in
            if let url {
                WhileJournalOpen(host: host, updates: updates) { opened in
                    ReviewWindow(
                        url: url, people: opened.people,
                        library: OpenLibrary.current().location.folder,
                        checkForUpdates: updates.isAvailable ? { updates.check() } : nil)
                }
            }
        }
        Settings {
            WhileJournalOpen(host: host, updates: updates) { opened in
                let open = OpenLibrary.current()
                SettingsView(
                    storage: StorageModel(
                        location: open.location,
                        readSongs: StorageModel.songsOnDisk(knownBy: opened.journal)),
                    people: opened.people, trash: SongTrash(journal: opened.journal, host: host),
                    problems: open.problems, pedals: pedals, updates: updates)
            }
            .environment(macInput)
        }
        // Help › What Started Again: all a started-fresh notice said in
        // brief, for anyone who practices here. Its command stands in for
        // the Window menu's, which would offer it on a Mac where nothing
        // started again, empty.
        Window("What Started Again", id: StartedAgainView.windowID) {
            StartedAgainView(host: host)
        }
        .commandsReplaced { StartedAgainCommand(host: host) }
        .defaultWindowPlacement { _, context in
            WindowPlacement(size: Self.firstSize(560, 560, on: context))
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
                .environment(macInput)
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

    /// The separation model; under UI test, a stand-in that downloads and
    /// separates without the network or the real model.
    @MainActor
    private static func makeSeparationModel() -> SeparationModel {
        #if DEBUG
            if isUITest { return UITestImport.separationModel() }
        #endif
        return SeparationModel()
    }

    /// The microphone or audio interface; a synthesized string under UI test.
    @MainActor
    private static func tunerInput() -> any SampleSource {
        #if DEBUG
            if isUITest {
                return SynthesizedInput(.aString(cents: UITestLibrary.tunerHearsInTune ? 0 : 8))
            }
        #endif
        return LiveInput { AppSettings.inputChannel }
    }

    /// How the tuner's input hears its own reference: as the Mac's sound
    /// path says; under UI test, when asked, as the Mac's microphone hears
    /// its speakers, four seconds from each string clicked, though silent.
    @MainActor
    private static func tunerHearsItsReference() -> TunerModel.HearsItsReference {
        #if DEBUG
            if UITestLibrary.tunerHearsItsReference {
                return { string, _ in
                    OwnReference(
                        of: string, soundingUntil: .now + .seconds(4), inputHearsTheOutput: true)
                }
            }
        #endif
        return TunerModel.throughTheSoundPath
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
