import AppKit
import Library
import Pipeline

/// What SwiftUI's scenes leave to AppKit: Quit saves first and asks
/// before it loses anything (``QuitSaves``), the app running on meanwhile,
/// as takes save off the main actor.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// The quit event, the Dock's Quit and logout's, meets the export's
    /// sheet as ⌘Q does (``QuitEvent``).
    func applicationDidFinishLaunching(_ notification: Notification) {
        QuitEvent.route()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let library = OpenLibrary.current()
        Task {
            let mayQuit = await QuitSaves.shared.mayQuit(library: library)
            sender.reply(toApplicationShouldTerminate: mayQuit)
        }
        return .terminateLater
    }

    /// Answers a quit event waiting for Quit that PracticeKit quits
    /// (``QuitEvent``), and removes the copies of songs' files lent only
    /// for a drop, which no import reads once the app has quit.
    func applicationWillTerminate(_ notification: Notification) {
        QuitEvent.answerWaiting(quits: true)
        do {
            try DroppedSongFile.removeCopies()
        } catch {
            // Quitting goes on: macOS empties its temporary folder in time.
        }
    }
}
