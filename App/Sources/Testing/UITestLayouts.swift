#if DEBUG
    import Foundation

    /// Window layouts under UI test. AppKit and SwiftUI keep each window's
    /// frame and column widths in the app's own settings, the Debug app's,
    /// beyond any store's reach, and open the next window at them: a
    /// window one test widened would open wide in the next. So every
    /// launch but a relaunch, which keeps them as a person's does, forgets
    /// them, and a test's windows open at their first size.
    @MainActor
    enum UITestLayouts {
        /// Forgets every window's frame and column widths, unless the test
        /// relaunched the app; outside UI tests, does nothing.
        static func forgetUnlessRelaunched() {
            guard UITestLibrary.isActive, !UITestLibrary.isRelaunch else { return }
            let defaults = UserDefaults.standard
            for key in defaults.dictionaryRepresentation().keys
            where key.hasPrefix("NSWindow Frame ") || key.hasPrefix("NSSplitView Subview Frames ") {
                defaults.removeObject(forKey: key)
            }
        }
    }
#endif
