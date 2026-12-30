import Journal
import Library
import PracticeVocabulary
import SwiftUI

extension FocusedValues {
    /// The window in front's way to move a song to the Trash.
    @Entry var songRemoval: SongRemoval?
    /// Where the window in front's person stands with each song, for Song
    /// › Song Status.
    @Entry var songStatus: SongStatusModel?
    /// The window in front's way to rename a song, for Song › Rename….
    @Entry var songRename: SongRename?
    /// The window in front's way to choose a song's artwork, for Song ›
    /// Choose Artwork….
    @Entry var songArtwork: SongArtwork?
}

/// The Song menu: what acts on the song the window shows, after Go and
/// before Playback, as Mail's Mailbox comes before Message (HIG, *The
/// menu bar*: an app's own menus between View and Window). Its groups:
/// the recording's own facts, set once per song (Rename…, Choose
/// Artwork…, Song Tempo… and Tuning and Capo…); where the person stands
/// with it (Song Status, Add to Setlist); its tab's and lyrics' files,
/// each import beside its removal; then the file it came from and the
/// Trash. A song row's menu has the same, as the HIG asks a context
/// menu's commands to be in the menu bar too.
///
/// Every item is always listed, so the menu keeps its shape, and dims
/// where it can't act: no song shown, no journal open, or a sheet in
/// front (``SheetInFront``), as a change of the song behind it would be
/// made unseen.
struct SongCommands: Commands {
    /// The open journal; nil while it isn't open, where every item dims.
    let journal: OpenJournal?
    @FocusedValue(\.library) private var library
    @FocusedValue(\.songRename) private var songRename
    @FocusedValue(\.songArtwork) private var songArtwork
    @FocusedValue(\.songStatus) private var songStatus
    @FocusedValue(\.setlists) private var setlists
    @FocusedValue(\.songRemoval) private var songRemoval
    @FocusedValue(\.importer) private var importer
    @FocusedValue(\.player) private var player

    /// Whether the window in front shows a sheet: an export, a report
    /// being shared, a person being added, a panel or an alert.
    private var windowShowsASheet: Bool { SheetInFront.shared.isShowing }

    /// The song the window shows, with the journal open and no sheet in
    /// front: what the menu acts on, every item alike. The one chosen in
    /// the sidebar, or the one a session plays, as Song Tempo… acts on
    /// the player's.
    private var song: Song? {
        journal == nil || windowShowsASheet ? nil : library?.selectedSong ?? player?.song
    }

    /// The player in front, none while a sheet is: its sheets and panels
    /// open only over the song.
    private var playerWithoutASheet: PlayerModel? {
        journal == nil || windowShowsASheet ? nil : player
    }

    /// The player in front with its song ready: the panels an import
    /// opens are shown only then.
    private var readyPlayer: PlayerModel? {
        playerWithoutASheet?.phase.isReady == true ? playerWithoutASheet : nil
    }

    var body: some Commands {
        CommandMenu("Song") {
            facts
            Divider()
            statusMenu
            AddToSetlistMenu(song: song, setlists: journal == nil ? nil : setlists) {
                library?.selection = .setlists
            }
            .disabled(windowShowsASheet)
            Divider()
            guides
            Divider()
            fileAndTrash
        }
    }

    /// Rename…, Choose Artwork…, Song Tempo… and Tuning and Capo…: the
    /// recording's own facts, set once per song.
    @ViewBuilder private var facts: some View {
        Button("Rename…") {
            SheetInFront.unlessShowing {
                if let song { songRename?.asked = song }
            }
        }
        .disabled(song == nil || songRename == nil)
        Button("Choose Artwork…") {
            SheetInFront.unlessShowing {
                if let song { songArtwork?.ask(for: song) }
            }
        }
        .disabled(song == nil || songArtwork?.canAsk != true)
        Button("Song Tempo…") { playerWithoutASheet?.isShowingTempo = true }
            .keyboardShortcut("b", modifiers: [.command, .option])
            .disabled(playerWithoutASheet.map(\.isFindingTempo) ?? true)
        // ⌥⌘U, as ⌥⌘T is the Mac's Show Toolbar (the HIG's *Keyboards*).
        Button("Tuning and Capo…") { playerWithoutASheet?.isShowingTuning = true }
            .keyboardShortcut("u", modifiers: [.command, .option])
            .disabled(playerWithoutASheet == nil)
    }

    /// The song's tab and lyrics: importing each beside removing it,
    /// which their panels offer too.
    @ViewBuilder private var guides: some View {
        Button("Import Tab…") {
            player?.tabLane.isShown = true
            player?.tabLane.isChoosingFile = true
        }
        .disabled(readyPlayer == nil)
        Button("Remove Tab") { player?.tabLane.remove() }
            .disabled(playerWithoutASheet?.tabLane.adopted == nil)
        Button("Import Lyrics File…") {
            player?.showsLyrics = true
            player?.isChoosingLyricsFile = true
        }
        .disabled(readyPlayer == nil)
        Button("Remove Lyrics") { player?.lyricsLane.remove() }
            .disabled(playerWithoutASheet?.lyricsLane.lyrics == nil)
    }

    /// Import Again…, for a song that can't play, and Move to Trash…, or
    /// Put Back for a song chosen in the Trash, as Finder's File menu
    /// swaps them; dimmed while a field types, as ⌘⌫ there deletes to
    /// the start of the line.
    @ViewBuilder private var fileAndTrash: some View {
        Button("Import Again…") {
            SheetInFront.unlessShowing {
                if let song { importer?.chooseFile(of: song.name) }
            }
        }
        .disabled(song.map { $0.isPlayable } != false || importer == nil)
        if let trashed = library?.selectedTrashed {
            Button("Put Back") {
                SheetInFront.unlessShowing {
                    songRemoval?.putBack(trashed)
                }
            }
            .keyboardShortcut(.delete, modifiers: .command)
            .disabled(
                journal == nil || songRemoval == nil || TextFieldTyping.shared.isTyping
                    || windowShowsASheet)
        } else {
            Button("Move to Trash…") {
                SheetInFront.unlessShowing {
                    if let song { songRemoval?.ask(about: song) }
                }
            }
            .keyboardShortcut(.delete, modifiers: .command)
            .disabled(song == nil || songRemoval == nil || TextFieldTyping.shared.isTyping)
        }
    }

    /// Where the person stands with the song, checked, to set as its
    /// row's menu and the player do. Its items dim with no song shown or
    /// nobody practicing; its title stays available, as the HIG asks of a
    /// submenu.
    private var statusMenu: some View {
        let song = song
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
        .disabled(song == nil || songStatus?.person == nil)
    }
}
