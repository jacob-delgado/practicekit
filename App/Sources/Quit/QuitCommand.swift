import AppKit
import Pipeline
import SwiftUI

/// ⌘Q, the app's own. AppKit refuses Quit under a sheet without asking
/// the app, and the export's sheet stays up while it exports, so Quit
/// meets the windows' export sheets first (``ExportSheetsAtQuit``), then
/// quits as AppKit's Quit does, saving and asking what else it asks
/// (``QuitSaves``). The quit event, from the Dock or a logout, meets
/// them alike (``QuitEvent``). SwiftUI makes the application object its
/// own, so the app can't take Quit over in `terminate(_:)` and keep
/// AppKit's item. Replacing that item drops its ⌥ alternate, Quit and
/// Keep Windows: keeping the windows for one quit has no public API.
struct QuitCommand: Commands {
    var body: some Commands {
        CommandGroup(replacing: .appTermination) {
            Button("Quit PracticeKit") {
                if ExportSheetsAtQuit.quit() == .goesOn { NSApp.terminate(nil) }
            }
            .keyboardShortcut("q")
        }
    }
}

/// What Quit does with the windows' export sheets before AppKit's Quit
/// goes on, each as its run says (``ExportRun/AtQuit``): with another
/// sheet up, which the person answers first, AppKit's Quit goes on, and
/// refuses, touching no export; an export, or a copy of its mixes,
/// running is asked about first; what runs or stops is stopped, and Quit
/// waits for its end, as the sheet says; a sheet with nothing running
/// closes.
@MainActor
enum ExportSheetsAtQuit {
    /// What a Quit comes to, as the export sheets have it.
    enum Outcome: Equatable {
        /// AppKit's Quit goes on now: nothing to stop, or another sheet
        /// up, under which AppKit refuses it.
        case goesOn
        /// The person kept the export, or the copy of its mixes, going.
        case kept
        /// What runs is stopping for Quit, which goes on once it ends.
        case waits
    }

    /// Whether a Quit waits for the export sheets' work to end: a second
    /// Quit, then, changes nothing, so nothing is asked twice.
    private static var isQuitting = false

    /// Quit, meeting the export sheets: with none open, it goes on at
    /// once; asked again while one stops for it, nothing changes, Quit
    /// going on once it ends.
    static func quit() -> Outcome {
        guard !isQuitting else { return .waits }
        let sheets = QuitSaves.shared.exportSheets
        let atQuit = sheets.map(\.run.atQuit)
        guard !atQuit.contains(.waits) else { return .waits }
        guard !anotherSheetShows(besides: sheets) else { return .goesOn }
        for running in [ExportRun.Running.export, .copy] where atQuit.contains(.asks(running)) {
            guard stopAndQuitIsChosen(running) else { return .kept }
        }
        return stopAndClose(sheets)
    }

    /// Stops what `sheets` run and closes those with nothing running,
    /// Quit waiting for the work to end; with neither, Quit goes on at
    /// once.
    private static func stopAndClose(_ sheets: [ExportModel]) -> Outcome {
        let stopping = sheets.compactMap(stopToQuit)
        let closing = sheets.filter { $0.run.atQuit == .closes }
        guard !stopping.isEmpty || !closing.isEmpty else { return .goesOn }
        if let said = sheets.lazy.compactMap(\.saidStoppingToQuit).first {
            AccessibilityNotification.Announcement(said).post()
        }
        for sheet in closing { sheet.close() }
        isQuitting = true
        // A sheet stopped for Quit closes itself once its work ends.
        Task {
            for work in stopping { await work.value }
            await terminateOnceNoSheetShows()
        }
        return .waits
    }

    /// Whether a window shows a sheet besides the export sheets open,
    /// which Quit can't close, as its question waits for the person.
    private static func anotherSheetShows(besides sheets: [ExportModel]) -> Bool {
        let exportSheets = sheets.count { $0.run.isOpen }
        return NSApp.windows.count { $0.attachedSheet != nil } > exportSheets
    }

    /// Stops `sheet`'s export, or its copy of mixes, for PracticeKit to
    /// quit as it ends, if one runs or stops; returns the work to wait
    /// for.
    private static func stopToQuit(_ sheet: ExportModel) -> Task<Void, Never>? {
        switch sheet.run.atQuit {
        case .asks, .stops: sheet.stopToQuit()
        case .nothingOpen, .closes, .waits: nil
        }
    }

    /// Asks whether to stop the export, or the copy of its mixes,
    /// running and quit; keeping on is Return's and Escape's, as a Quit
    /// pressed by a slip interrupts nothing.
    private static func stopAndQuitIsChosen(_ running: ExportRun.Running) -> Bool {
        let (title, text, keepGoing) =
            switch running {
            case .export:
                (
                    "Practice mixes are still being made.",
                    "If you quit now, the export stops once the mix being made is finished, "
                        + "and then PracticeKit quits. The mixes made so far are kept, and next "
                        + "time you export, PracticeKit makes only the mixes still missing.",
                    "Keep Exporting"
                )
            case .copy:
                (
                    "Practice mixes are still being copied.",
                    "If you quit now, the copy stops once the mix being copied is finished, and "
                        + "then PracticeKit quits. The folder you chose keeps the mixes copied so "
                        + "far, and choosing Copy Mixes To… again finishes it.",
                    "Keep Copying"
                )
            }
        // Neither answer loses what's made or copied, so neither is drawn
        // as destructive.
        let chosen = AlertQuestion.ask(
            title: title, text: text,
            buttons: [
                .init(title: keepGoing, isDestructive: false),
                .init(title: "Stop and Quit", isDestructive: false),
            ],
            escape: 0)
        return chosen == 1
    }

    /// Hands Quit to AppKit once no window shows a sheet, as an export's
    /// sheet just closed may still be going, and AppKit refuses Quit
    /// under one, waiting two seconds at most before handing it over all
    /// the same. Quit runs from the main
    /// run loop, never this task: AppKit waits for the app delegate's
    /// later answer inside the call, and a task waiting there would hold
    /// the main queue, which runs that answer's task only once this one
    /// returns. Returning, Quit was cancelled or refused, and a quit
    /// event waiting for it hears so (``QuitEvent``).
    private static func terminateOnceNoSheetShows() async {
        var waited = 0
        while waited < 40, NSApp.windows.contains(where: { $0.attachedSheet != nil }) {
            do {
                try await Task.sleep(for: .milliseconds(50))
            } catch {
                // Not cancelled by anything: quit now rather than never.
                break
            }
            waited += 1
        }
        RunLoop.main.perform {
            MainActor.assumeIsolated {
                NSApp.terminate(nil)
                // Still running: something asked was answered Cancel.
                isQuitting = false
                QuitEvent.answerWaiting(quits: false)
            }
        }
    }
}
