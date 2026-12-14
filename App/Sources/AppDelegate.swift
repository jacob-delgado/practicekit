import AppKit
import Library

/// What SwiftUI's scenes leave to AppKit: Quit asks before it loses a
/// save that failed and waits for Try Again (``LibraryProblems``), having
/// tried each again first.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let problems = OpenLibrary.current().problems
        while problems.wouldLoseSaves, !problems.saveBeforeQuitting() {
            switch Self.ask(problems.lostAtQuit) {
            case .alertFirstButtonReturn: continue
            case .alertSecondButtonReturn: return .terminateNow
            default: return .terminateCancel
            }
        }
        return .terminateNow
    }

    /// Asks whether to try the saves again, quit without them or not quit,
    /// saying `lost`, what quitting would lose.
    private static func ask(_ lost: String?) -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Some changes couldn't be saved"
        alert.informativeText = lost ?? ""
        alert.addButton(withTitle: "Try Again")
        alert.addButton(withTitle: "Quit Anyway").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        return alert.runModal()
    }
}
