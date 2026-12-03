import SwiftUI

@main
struct PracticeKitApp: App {
    @State private var metronome = MetronomeModel(offline: Self.isUITest)

    var body: some Scene {
        WindowGroup {
            MainWindow()
                .windowFrameAutosave("PracticeKit Main Window")
        }
        .defaultWindowPlacement { _, context in
            Self.firstPlacement(1200, 800, on: context)
        }
        .commands {
            LibraryCommands()
            PlaybackCommands()
            SessionCommands()
        }
        // In the Window menu, with Shift-Command-M; Space starts and stops it.
        Window("Metronome", id: "metronome") {
            MetronomeView(model: metronome)
                .windowFrameAutosave("PracticeKit Metronome")
        }
        .keyboardShortcut("m", modifiers: [.command, .shift])
        .defaultWindowPlacement { _, context in
            Self.firstPlacement(560, 780, on: context)
        }
    }

    /// UI tests render the metronome offline: no sound device needed.
    private static var isUITest: Bool {
        #if DEBUG
            UITestLibrary.isActive
        #else
            false
        #endif
    }

    /// A window's size the first time it opens: the size it was designed
    /// for, made smaller to fit a small screen. Later openings use the frame
    /// the person left it at.
    /// Under UI test, the 900 by 532 the system chose before windows had a
    /// designed size (smaller windows keep theirs): CI's virtual display
    /// reports a larger visible area than it shows, so a size computed from
    /// it lands part of the window off-screen. UI tests check behavior, not
    /// the first-launch size.
    static func firstPlacement(
        _ width: Double, _ height: Double, on context: WindowPlacementContext
    )
        -> WindowPlacement
    {
        isUITest
            ? WindowPlacement(size: CGSize(width: min(width, 900), height: min(height, 532)))
            : WindowPlacement(size: firstSize(width, height, on: context))
    }

    static func firstSize(
        _ width: Double, _ height: Double, on context: WindowPlacementContext
    ) -> CGSize {
        let screen = context.defaultDisplay.visibleRect.size
        return CGSize(
            width: min(width, screen.width * 0.9), height: min(height, screen.height * 0.9))
    }
}
