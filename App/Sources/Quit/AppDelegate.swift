import AppKit
import Library

/// What SwiftUI's scenes leave to AppKit: Quit saves first and asks
/// before it loses anything (``QuitSaves``), the app running on meanwhile,
/// as takes save off the main actor.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let problems = OpenLibrary.current().problems
        Task {
            let mayQuit = await QuitSaves.shared.mayQuit(library: problems)
            sender.reply(toApplicationShouldTerminate: mayQuit)
        }
        return .terminateLater
    }
}
