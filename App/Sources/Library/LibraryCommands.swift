import Controllers
import SwiftUI

extension FocusedValues {
    /// The import queue of the window in front, for the File menu.
    @Entry var importer: ImportModel?
    /// The library of the window in front, for the Go menu.
    @Entry var library: LibraryModel?
    /// The export sheet of the window in front, for the File menu.
    @Entry var exporter: ExportModel?
    /// The window in front's Share Practice Report sheet.
    @Entry var reportSharing: ReportSharing?
    /// The window in front's way to move a song to the Trash.
    @Entry var songRemoval: SongRemoval?
    /// The window in front's setlists, for File › New Setlist….
    @Entry var setlists: SetlistsModel?
}

/// File → New Setlist…, Import Songs…, Export Practice Mixes…, Move to
/// Trash…, Back Up Library… and Restore from Backup…, beside New (HIG:
/// "The menu bar").
struct LibraryCommands: Commands {
    @FocusedValue(\.importer) private var importer
    @FocusedValue(\.exporter) private var exporter
    @FocusedValue(\.library) private var library
    @FocusedValue(\.reportSharing) private var reportSharing
    @FocusedValue(\.songRemoval) private var songRemoval
    @FocusedValue(\.setlists) private var setlists
    @Environment(\.openWindow) private var openWindow

    /// Whether the window in front shows a sheet: an export, a report
    /// being shared, a person being added, a panel or an alert. A command
    /// that would show another is dimmed by it (``SheetInFront``).
    private var windowShowsASheet: Bool { SheetInFront.shared.isShowing }

    /// Does `show` unless the window in front shows a sheet already, as a
    /// key may reach a command before its menu redraws.
    private func unlessASheetShows(_ show: () -> Void) {
        guard !SheetInFront.isShowingNow else { return }
        show()
    }

    var body: some Commands {
        CommandGroup(after: .newItem) {
            // From any screen: on to Setlists, which asks for its name.
            Button("New Setlist…") {
                unlessASheetShows {
                    library?.selection = .setlists
                    setlists?.isAskingForNewSetlist = true
                }
            }
            .keyboardShortcut("n", modifiers: [.command, .option])
            .disabled(library == nil || setlists == nil || windowShowsASheet)
            Button("Import Songs…") { unlessASheetShows { importer?.chooseFiles() } }
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .disabled(importer == nil || windowShowsASheet)
            Button("Export Practice Mixes…") {
                // While an export runs, its sheet shows it already.
                unlessASheetShows { exporter?.present() }
            }
            .keyboardShortcut("e", modifiers: .command)
            .disabled(exporter == nil || windowShowsASheet)
            Divider()
            // The song the window shows; dimmed while a field types, as
            // ⌘⌫ there deletes to the start of the line.
            Button("Move to Trash…") {
                unlessASheetShows {
                    if let song = library?.selectedSong { songRemoval?.ask(about: song) }
                }
            }
            .keyboardShortcut(.delete, modifiers: .command)
            .disabled(
                library?.selectedSong == nil || songRemoval == nil
                    || TextFieldTyping.shared.isTyping || windowShowsASheet)
            Divider()
            // Dimmed under a sheet as the commands that show one are: a
            // panel over a sheet would ask about the library while the
            // sheet waits on it.
            Button("Back Up Library…") { unlessASheetShows { BackupActions.backUp() } }
                .disabled(windowShowsASheet)
            Button("Restore from Backup…") { unlessASheetShows { BackupActions.restore() } }
                .disabled(windowShowsASheet)
            Divider()
            Button("Share Practice Report…") { unlessASheetShows { reportSharing?.open() } }
                .disabled(reportSharing == nil || windowShowsASheet)
            Button("Open Report or Reply…") {
                ReportFiles.open { openWindow(id: "review", value: $0) }
            }
            #if DEBUG
                if UITestLibrary.isActive {
                    Button("Review This Week’s Report") { reportSharing?.reviewsThisWeek = true }
                    // What a MIDI pedal sends, which no key press can.
                    Button("Pedal: Clean") {
                        NotificationCenter.default.post(
                            name: .controlAction, object: ControlAction.clean.rawValue)
                    }
                }
            #endif
        }
        CommandMenu("Go") {
            Button("Back") { library?.goBack() }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(library?.history.canGoBack != true)
            Button("Forward") { library?.goForward() }
                .keyboardShortcut("]", modifiers: .command)
                .disabled(library?.history.canGoForward != true)
        }
    }
}
