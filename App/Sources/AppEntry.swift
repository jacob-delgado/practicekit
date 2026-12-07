import SwiftUI

/// Starts PracticeKit, or, when Xcode runs the app only to host its
/// previews, an app that opens nothing.
@main
enum AppEntry {
    @MainActor
    static func main() {
        #if DEBUG
            if hostsPreviews {
                PreviewHost.main()
                return
            }
        #endif
        PracticeKitApp.main()
    }

    #if DEBUG
        /// Whether Xcode runs the app only to host its previews.
        static var hostsPreviews: Bool {
            ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
        }
    #endif
}

#if DEBUG
    /// The app a preview runs in. Xcode launches the whole app to host a
    /// preview, and under it SwiftUI traps placing a window that has
    /// `defaultWindowPlacement`, as PracticeKit's first window does
    /// (Xcode 27.2, macOS 27.2): every preview crashed before drawing. It
    /// also keeps a preview from opening the person's library or the
    /// microphone.
    private struct PreviewHost: App {
        init() {
            // Whatever the Mac's appearance, a preview draws light unless
            // it asks for dark (`.preferredColorScheme(.dark)`), so each
            // screen's light and dark previews show both.
            NSApplication.shared.appearance = NSAppearance(named: .aqua)
        }

        var body: some Scene {
            Settings { EmptyView() }
        }
    }
#endif
