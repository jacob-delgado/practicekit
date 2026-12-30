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
    /// The window in front's setlists, for File › New Setlist….
    @Entry var setlists: SetlistsModel?
}

/// The library's commands in the File menu, in the HIG's order (*The
/// menu bar*, File menu: New, Open, Close, Export As…): New Setlist…
/// and Open Report or Reply… beside New; after Close, Import Songs… and
/// Add Songs Again; then Export Practice Mixes…, Share Practice
/// Report…, and the review window's Send Reply…. What acts on the song
/// the window shows is the Song menu's (`SongCommands`).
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
    @FocusedValue(\.setlists) private var setlists
    @FocusedValue(\.sendReply) private var sendReply
    @FocusedValue(\.calendarToday) private var calendarToday
    #if DEBUG
        @FocusedValue(\.songArtwork) private var songArtwork
    #endif
    @Environment(\.openWindow) private var openWindow

    /// Whether the window in front shows a sheet: an export, a report
    /// being shared, a person being added, a panel or an alert. A command
    /// that would show another is dimmed by it (``SheetInFront``).
    private var windowShowsASheet: Bool { SheetInFront.shared.isShowing }

    var body: some Commands {
        // A window app's File menu holds no `.saveItem` group: Close
        // stands alone, and nothing placed beside Save shows. What follows
        // Close goes before `.importExport`, and what goes out before
        // `.printItem`.
        CommandGroup(after: .newItem) { newAndOpen }
        CommandGroup(before: .importExport) { imports }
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
            Divider()
            // Calendar's Go to Today, named for the calendar: here Go to
            // Today opens the Today page.
            Button("Today in the Calendar") { calendarToday?.show() }
                .keyboardShortcut("t", modifiers: .command)
                .disabled(calendarToday == nil || windowShowsASheet)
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
        /// A repeat of the key `keyCode`, to the window in front, as the
        /// keyboard sends one while the key is held.
        private static func postRepeat(ofKey keyCode: UInt16, typing characters: String) {
            let window = NSApp.keyWindow
            let held = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window?.windowNumber ?? 0, context: nil, characters: characters,
                charactersIgnoringModifiers: characters, isARepeat: true, keyCode: keyCode)
            if let held { NSApp.postEvent(held, atStart: false) }
        }

        /// The file `write` makes, chosen as the artwork of the song the
        /// window shows, as Choose Artwork…'s panel would give it.
        private func chooseArtwork(_ write: () throws -> URL) {
            guard let song = library?.selectedSong else { return }
            do {
                songArtwork?.choose(try write(), for: song)
            } catch {
                // Not written: the test finds no change to undo, and fails there.
            }
        }

        /// A take of Song B's by whoever practices, saved once Song B is in
        /// the Trash, so its row waits for the song to come back, as a take
        /// saved as its song went there does.
        private func saveATakeOfSongBInTheTrash() {
            guard let journal, let person = journal.people.current,
                let song = library?.trashed.first(where: { $0.title == "Song B" })
            else { return }
            let facts = TakeFacts(sourceStartStemFrame: 0, speed: 1, recordedAt: .now)
            let sound = song.folder.appending(path: "takes/\(facts.id).flac")
            _ = journal.takeRows.save(
                SavedTake(
                    person: person.id, song: song.id, songName: song.title, facts: facts,
                    sound: sound))
        }

        /// What Finder's Empty Trash does to the songs the window lists in
        /// the Trash: their folders gone for good.
        private func emptyTheTrashInFinder() {
            for song in library?.trashed ?? [] {
                do {
                    try FileManager.default.removeItem(at: song.folder)
                } catch {
                    // Still there: the test finds the question it didn't
                    // expect, and fails there.
                    continue
                }
            }
        }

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
                // What only a slow drive would do: the library's read,
                // held while the test reads the window, goes on.
                Button("Let the Library Be Read") { UITestLibrary.readsGoOn = true }
                // What a MIDI pedal sends, which no key press can.
                Button("Pedal: Clean") {
                    NotificationCenter.default.post(
                        name: .controlAction, object: ControlAction.clean.rawValue)
                }
                Button("Pedal: Miss") {
                    NotificationCenter.default.post(
                        name: .controlAction, object: ControlAction.miss.rawValue)
                }
                // What a key or a page turner's pedal held down sends after
                // its first press, which a test can't hold: a repeat.
                Button("Key Repeat: K") { Self.postRepeat(ofKey: 40, typing: "k") }
                Button("Key Repeat: Return") { Self.postRepeat(ofKey: 36, typing: "\r") }
                // What Finder does behind the app's back, which no window
                // hears until it reads the library again.
                Button("Move Song B to the Trash in Finder") {
                    do {
                        try UITestLibrary.moveToTheTrashInFinder("Song B")
                    } catch {
                        // Not moved: the test finds no Trash, and fails there.
                    }
                }
                // What a take saved as its song went to the Trash says,
                // which a test can't time: Song B's, once it is there.
                Button("Say Song B's Take Went to the Trash With It") {
                    guard let song = library?.trashed.first(where: { $0.title == "Song B" }) else {
                        return
                    }
                    // After the menu closes, as a take's save says it.
                    Task {
                        PlayerModel.sayTakeGoneWithItsSong(recordedWith: song.title, id: song.id)
                    }
                }
                // What a take saved as its song went to the Trash leaves,
                // which a test can't time: a take of Song B's waiting for
                // it, once it is there; then what Finder's Empty Trash
                // does to it.
                Button("Save a Take of Song B as It Goes to the Trash") {
                    saveATakeOfSongBInTheTrash()
                }
                Button("Empty the Trash in Finder") { emptyTheTrashInFinder() }
                // What Choose Artwork…'s panel gives, which a test can't
                // pick in it: a picture, and a song file without artwork.
                Button("Choose a Picture as the Artwork") {
                    chooseArtwork(UITestLibrary.writeArtworkPicture)
                }
                Button("Choose a Song File Without Artwork as the Artwork") {
                    chooseArtwork(UITestLibrary.writeSongFileWithoutArtwork)
                }
            }
        }
    #endif
}
