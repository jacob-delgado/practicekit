import SwiftUI

@main
struct PracticeKitApp: App {
    @State private var metronome = MetronomeModel(offline: Self.isUITest)

    var body: some Scene {
        WindowGroup {
            MainWindow()
        }
        .commands {
            LibraryCommands()
            PlaybackCommands()
            SessionCommands()
        }
        // In the Window menu, with Shift-Command-M; Space starts and stops it.
        Window("Metronome", id: "metronome") {
            MetronomeView(model: metronome)
        }
        .keyboardShortcut("m", modifiers: [.command, .shift])
        .defaultSize(width: 560, height: 780)
    }

    /// UI tests render the metronome offline: no sound device needed.
    private static var isUITest: Bool {
        #if DEBUG
            UITestLibrary.isActive
        #else
            false
        #endif
    }
}
