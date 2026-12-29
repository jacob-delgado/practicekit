import Journal
import PracticeVocabulary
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
    /// Where the window in front's person stands with each song, for File
    /// › Song Status.
    @Entry var songStatus: SongStatusModel?
    /// The window in front's way to rename a song, for File › Rename Song….
    @Entry var songRename: SongRename?
}

/// The library's commands in the File menu, in the HIG's order (*The
/// menu bar*, File menu: New, Open, Close, Rename…, Move To…, Export
/// As…): New Setlist… and Open Report or Reply… beside New; after Close,
/// for the song the window shows, Add to Setlist, Song Status, Rename
/// Song… and Move to Trash… (Put Back for a song chosen in the Trash),
/// then Import Songs… and Add Songs Again; then Export Practice Mixes…,
/// Share Practice Report…, and the review window's Send Reply…. A song
/// row's menu has the same, and the HIG asks a context menu's commands
/// to be in the menu bar too.
struct LibraryCommands: Commands {
    /// The open journal, which a reply is taken into; nil while it isn't
    /// open.
    let journal: OpenJournal?
    /// Checks for a newer PracticeKit, which a file from a newer version
    /// offers; nil where the app can't.
    let checkForUpdates: (() -> Void)?
    @FocusedValue(\.importer) private var importer
    @FocusedValue(\.exporter) private var exporter
    @FocusedValue(\.library) private var library
    @FocusedValue(\.reportSharing) private var reportSharing
    @FocusedValue(\.songRemoval) private var songRemoval
    @FocusedValue(\.setlists) private var setlists
    @FocusedValue(\.songStatus) private var songStatus
    @FocusedValue(\.songRename) private var songRename
    @FocusedValue(\.sendReply) private var sendReply
    @Environment(\.openWindow) private var openWindow

    /// Whether the window in front shows a sheet: an export, a report
    /// being shared, a person being added, a panel or an alert. A command
    /// that would show another is dimmed by it (``SheetInFront``).
    private var windowShowsASheet: Bool { SheetInFront.shared.isShowing }

    var body: some Commands {
        // A window app's File menu holds no `.saveItem` group: Close
        // stands alone, and nothing placed beside Save shows. What follows
        // Close goes before `.importExport`, where the player's tab and
        // lyrics go after it (`GuideCommands`), and what goes out before
        // `.printItem`. Groups placed before and after one placement meet
        // with no separator: the library's imports end with their own, so
        // Import Tab… doesn't read as one of them.
        CommandGroup(after: .newItem) { newAndOpen }
        CommandGroup(before: .importExport) {
            songCommands
            Divider()
            imports
            Divider()
        }
        CommandGroup(before: .printItem) { exports }
        #if DEBUG
            CommandGroup(after: .printItem) { uiTestCommands }
        #endif
        CommandMenu("Go") {
            Button("Back") { library?.goBack() }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(library?.history.canGoBack != true)
            Button("Forward") { library?.goForward() }
                .keyboardShortcut("]", modifiers: .command)
                .disabled(library?.history.canGoForward != true)
        }
    }

    /// File › New Setlist… and Open Report or Reply…: what makes something
    /// new, and Open.
    @ViewBuilder private var newAndOpen: some View {
        // From any screen: on to Setlists, which asks for its name.
        Button("New Setlist…") {
            SheetInFront.unlessShowing {
                library?.selection = .setlists
                setlists?.isAskingForNewSetlist = true
            }
        }
        .keyboardShortcut("n", modifiers: [.command, .option])
        .disabled(library == nil || setlists == nil || windowShowsASheet)
        Button("Open Report or Reply…") {
            ReportFiles.open(into: journal, checkForUpdates: checkForUpdates) {
                openWindow(id: "review", value: $0)
            }
        }
        // ⌘O, a Mac app's Open…: the app's only Open, Import Songs… being
        // ⇧⌘O.
        .keyboardShortcut("o", modifiers: .command)
    }

    /// The song the window shows: Add to Setlist, Song Status, Rename
    /// Song… and Move to Trash…, or Put Back for a song chosen in the Trash.
    @ViewBuilder private var songCommands: some View {
        // Nothing of a journal while it isn't open; dimmed, as the items
        // beside them are, in a window that shows no song.
        if journal != nil {
            AddToSetlistMenu(song: library?.selectedSong, setlists: setlists) {
                library?.selection = .setlists
            }
            .disabled(windowShowsASheet)
            statusMenu
            // Named for what it renames, as File holds more than songs; the
            // row's menu, on the song, says "Rename…".
            Button("Rename Song…") {
                SheetInFront.unlessShowing {
                    if let song = library?.selectedSong { songRename?.asked = song }
                }
            }
            .disabled(library?.selectedSong == nil || songRename == nil || windowShowsASheet)
        }
        // The song the window shows, or Put Back for one chosen in the
        // Trash, as Finder's File menu swaps them; dimmed while a field
        // types, as ⌘⌫ there deletes to the start of the line.
        if let trashed = library?.selectedTrashed {
            Button("Put Back") {
                SheetInFront.unlessShowing {
                    songRemoval?.putBack(trashed)
                }
            }
            .keyboardShortcut(.delete, modifiers: .command)
            .disabled(songRemoval == nil || TextFieldTyping.shared.isTyping || windowShowsASheet)
        } else {
            Button("Move to Trash…") {
                SheetInFront.unlessShowing {
                    if let song = library?.selectedSong { songRemoval?.ask(about: song) }
                }
            }
            .keyboardShortcut(.delete, modifiers: .command)
            .disabled(
                library?.selectedSong == nil || songRemoval == nil
                    || TextFieldTyping.shared.isTyping || windowShowsASheet)
        }
    }

    /// File › Import Songs…, and Add Songs Again while the window's
    /// library has songs without details.
    @ViewBuilder private var imports: some View {
        Button("Import Songs…") { SheetInFront.unlessShowing { importer?.chooseFiles() } }
            .keyboardShortcut("o", modifiers: [.command, .shift])
            .disabled(importer == nil || windowShowsASheet)
        // Only while the window's library has songs without details: after
        // a fresh start, or a song from another Mac, as Finder shows Put
        // Back only for what is in the Trash.
        if let library, !library.withoutDetails.folders.isEmpty {
            Button("Add Songs Again") { library.addAgain() }
                .disabled(!library.withoutDetails.canAddAgain || windowShowsASheet)
        }
    }

    /// File › Export Practice Mixes…, Share Practice Report… and Send
    /// Reply…: what goes out, as Export As… does. One group: SwiftUI
    /// doesn't say in what order two groups placed alike appear, and the
    /// review window's group, placed before Print as this one is, came
    /// first.
    @ViewBuilder private var exports: some View {
        Button("Export Practice Mixes…") {
            // While an export runs, its sheet shows it already.
            SheetInFront.unlessShowing { exporter?.present() }
        }
        .keyboardShortcut("e", modifiers: .command)
        .disabled(exporter == nil || windowShowsASheet)
        Button("Share Practice Report…") {
            SheetInFront.unlessShowing { reportSharing?.open() }
        }
        .disabled(reportSharing == nil || windowShowsASheet)
        // ⌘Return, where its shortcut is said; not Return, which a
        // comment field takes as it is typed, where the window's Return
        // sent a reply half written.
        Button("Send Reply…") { sendReply?.send() }
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(sendReply == nil)
    }

    #if DEBUG
        /// What a UI test asks of the app that no person's command does,
        /// at the File menu's end, and only under UI test.
        @ViewBuilder private var uiTestCommands: some View {
            if UITestLibrary.isActive {
                Button("Review This Week's Report") { reportSharing?.reviewsThisWeek = true }
                Button("Review This Week's Report From a Copy") {
                    reportSharing?.reviewsThisWeekFromACopy = true
                }
                // What a reply from the reviewer would bring, opened as
                // Open Report or Reply… opens it, without its panel.
                Button("Take In a Reply to This Week's Report") {
                    if let reply = UITestReview.writeReply() {
                        ReportFiles.open(reply, into: journal, checkForUpdates: nil) { _ in }
                    }
                }
                // What only time would do: the practice history's update,
                // held while the test reads it, goes on.
                Button("Let the Practice History Update") {
                    UITestJournal.practiceHistoryUpdateGoesOn = true
                }
                // What a MIDI pedal sends, which no key press can.
                Button("Pedal: Clean") {
                    NotificationCenter.default.post(
                        name: .controlAction, object: ControlAction.clean.rawValue)
                }
                // What Finder does behind the app's back, which no window
                // hears until it reads the library again.
                Button("Move Song B to the Trash in Finder") {
                    do {
                        try UITestLibrary.moveToTheTrashInFinder("Song B")
                    } catch {
                        // Not moved: the test finds no Trash, and fails there.
                    }
                }
            }
        }
    #endif

    /// The song the window shows: where its person stands with it, checked,
    /// to set as its row's menu and the player do. Its items are dimmed
    /// with no song chosen, nobody practicing, or a sheet showing, as a
    /// change of the song behind it would be made unseen; its title stays
    /// available, as the HIG asks of a submenu.
    private var statusMenu: some View {
        let song = library?.selectedSong
        return Menu("Song Status") {
            ForEach(SongProgress.Status.allCases, id: \.self) { status in
                Toggle(
                    SongStatusModel.title(status),
                    isOn: Binding {
                        song.flatMap { songStatus?.status(of: $0) } == status
                    } set: { chosen in
                        if chosen, let song, !SheetInFront.isShowingNow {
                            songStatus?.set(status, for: song)
                        }
                    })
            }
        }
        .disabled(song == nil || songStatus?.person == nil || windowShowsASheet)
    }
}
