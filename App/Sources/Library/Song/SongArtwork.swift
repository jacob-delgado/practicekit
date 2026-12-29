import Foundation
import ImageIO
import Library
import Observation
import Pipeline
import PracticeVocabulary
import SwiftUI
import UniformTypeIdentifiers

/// A song's artwork chosen from a file (Song › Choose Artwork…, or its
/// row's): the panel asking for it, the cover saved in the song's folder,
/// Edit › Undo Artwork Change, and what's said when the file gives none
/// or the cover couldn't be saved.
@MainActor
@Observable
final class SongArtwork {
    /// What an alert says, while it does.
    enum Said: Equatable, Identifiable {
        /// `file`, a song file chosen for `song`, has no artwork.
        case noArtwork(file: String, song: Song)
        /// `file`, chosen for `song`, gives no cover, `because`: nil
        /// where the panel couldn't give the file.
        case unusable(file: String?, song: Song, because: ChosenArtwork.Unusable)
        /// `cover`, or none, wasn't saved as `song`'s, `because`.
        case unsaved(SongImporter.ArtworkFailure, cover: Data?, song: Song)

        var id: String {
            switch self {
            case .noArtwork(let file, let song): "no artwork \(file) \(song.id)"
            case .unusable(let file, let song, let why):
                "unusable \(file ?? "") \(song.id) \(why)"
            case .unsaved(let why, _, let song): "unsaved \(why) \(song.id)"
            }
        }

        /// The song the file was chosen for.
        var song: Song {
            switch self {
            case .noArtwork(_, let song), .unusable(_, let song, _), .unsaved(_, _, let song): song
            }
        }
    }

    /// What Edit › Undo and Redo name a change of a song's artwork.
    static let changeName = "Artwork Change"

    /// The song whose artwork the panel asks for, while it does.
    var asked: Song?
    /// What an alert says, while it does.
    var said: Said?
    /// Edit › Undo and Redo Artwork Change, while the window shows.
    @ObservationIgnored let undo = UndoOffers()
    @ObservationIgnored private let chosen: ChosenArtwork
    @ObservationIgnored private let show: (SongID) -> Void
    /// The cover each song changed here was left with, and when, for
    /// Undo to stand on: one changed another way since (Save Artwork
    /// Again, Separate Again) ends Undo and Redo, so neither puts back
    /// an older cover over it.
    @ObservationIgnored private var left: [SongID: Left] = [:]

    /// A song's cover as a change here left it.
    private struct Left {
        let cover: CoverArtFile?
        let since: Date
    }

    /// Chooses covers for the songs of `library`, showing a song with
    /// `show` as its change is undone or redone.
    init(library: LibraryLocation, show: @escaping (SongID) -> Void) {
        chosen = ChosenArtwork(library: library)
        self.show = show
    }

    /// The files the panel offers: every picture ImageIO reads, and song
    /// files, as Import Songs… takes them.
    static let types: [UTType] = {
        let pictures = (CGImageSourceCopyTypeIdentifiers() as? [String] ?? [])
            .compactMap { UTType($0) }
        return pictures + [.audio, .movie]
    }()

    /// What the panel says over its files.
    static func panelMessage(for song: Song) -> String {
        "Choose a picture, or a song file that has artwork, for “\(song.name)”."
    }

    /// Takes the cover `file` gives as `song`'s, or says why it can't.
    func choose(_ file: URL, for song: Song) {
        Task {
            let cover: Data
            do throws(ChosenArtwork.Unusable) {
                cover = try await ChosenArtwork.cover(from: file)
            } catch .noArtwork {
                said = .noArtwork(file: file.lastPathComponent, song: song)
                return
            } catch {
                said = .unusable(file: file.lastPathComponent, song: song, because: error)
                return
            }
            await save(cover, for: song)
        }
    }

    /// What the panel answered for `song`: its file, or a failure to open
    /// it, said as a file that couldn't be read.
    func panelAnswered(_ answer: Result<URL, any Error>, for song: Song) {
        switch answer {
        case .success(let file): choose(file, for: song)
        case .failure:
            said = .unusable(file: nil, song: song, because: .unreadable)
        }
    }

    /// Saves `cover`, or none, as `song`'s again, for the alert's Try
    /// Again.
    func tryAgain(_ cover: Data?, for song: Song) {
        Task { await save(cover, for: song) }
    }

    /// Ends Undo and Redo here once a song changed here was listed with
    /// another cover written since, or isn't listed at all.
    func libraryRead(_ songs: [Song]) {
        for (id, left) in left {
            let listed = songs.first { $0.id == id }
            guard let listed else { return endUndo() }
            guard let cover = listed.coverArt, cover != left.cover else { continue }
            if (cover.written ?? .distantFuture) > left.since { return endUndo() }
        }
    }

    /// Puts `cover`, or none, in as `song`'s, and offers putting back the
    /// one it replaced.
    private func save(_ cover: Data?, for song: Song) async {
        do throws(SongImporter.ArtworkFailure) {
            let replaced = try await chosen.replaceCover(of: song.id, with: cover)
            saved(song)
            offerStep(song, to: replaced, from: cover)
        } catch {
            said = .unsaved(error, cover: cover, song: song)
        }
    }

    /// Offers Edit › Undo, or Redo while undoing, Artwork Change: `song`'s
    /// cover from `current` back to `cover`.
    private func offerStep(_ song: Song, to cover: Data?, from current: Data?) {
        undo.offer(Self.changeName) { [weak self] in
            self?.step(song, to: cover, from: current)
        }
    }

    /// Edit › Undo or Redo Artwork Change: the opposite offered at once,
    /// while the undo manager is stepping, before the save, which waits
    /// its turn; the song shown, as what changed is seen there.
    private func step(_ song: Song, to cover: Data?, from current: Data?) {
        offerStep(song, to: current, from: cover)
        show(song.id)
        Task {
            do throws(SongImporter.ArtworkFailure) {
                _ = try await chosen.replaceCover(of: song.id, with: cover)
                saved(song)
            } catch {
                endUndo()
                said = .unsaved(error, cover: cover, song: song)
            }
        }
    }

    /// `song`'s cover changed here: kept as it was left, read again by
    /// every window, and said to VoiceOver.
    private func saved(_ song: Song) {
        let folder = song.folder
        let cover = CoverArt.names.lazy.map { folder.appending(path: $0) }
            .first { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
            .map(CoverArtFile.init(at:))
        left[song.id] = Left(cover: cover, since: cover?.written ?? .now)
        NotificationCenter.default.post(name: .libraryChanged, object: nil)
        AccessibilityNotification.Announcement("Artwork changed").post()
    }

    private func endUndo() {
        undo.end()
        left = [:]
    }
}

extension SongArtwork.Said {
    /// The alert's title.
    var title: String {
        switch self {
        case .noArtwork(let file, _): "“\(file)” Has No Artwork"
        case .unusable(let file?, _, _): "Couldn't Use “\(file)”"
        case .unusable(nil, _, _): "Couldn't Use the File"
        case .unsaved: "Couldn't Save the Artwork"
        }
    }

    /// The alert's message: why, and what to do.
    var message: String {
        switch self {
        case .noArtwork: "Choose a picture, or a song file that has artwork."
        case .unusable(_, _, .unreadable):
            "PracticeKit couldn't read it. Choose it again, or another picture or song file."
        case .unusable(_, _, .artworkNotAPicture):
            "Its artwork isn't a picture PracticeKit can read. Choose a picture, or another song file that has artwork."
        case .unusable(_, _, .notAPicture), .unusable(_, _, .noArtwork):
            "It isn't a picture PracticeKit can read. Choose another picture, or a song file that has artwork."
        case .unsaved(let why, _, _): ChosenArtwork.unsaved(why)
        }
    }

    /// The alert's buttons, the default first: another file to choose, or
    /// Try Again where it can work, and Cancel; OK alone where nothing
    /// can.
    var buttons: [String] {
        switch self {
        case .noArtwork, .unusable: [Self.chooseAnother, Self.cancel]
        case .unsaved(let why, _, _): why.canTryAgain ? [Self.tryAgain, Self.cancel] : [Self.okay]
        }
    }

    static let chooseAnother = "Choose Another File…"
    static let tryAgain = "Try Again"
    static let cancel = "Cancel"
    static let okay = "OK"
}

/// Choose Artwork…'s panel on the window, and its alerts; the window's
/// `SongArtwork` in the menu bar, and its Undo on the window's undo
/// manager while the window shows.
struct ChoosesArtwork: ViewModifier {
    @Bindable var artwork: SongArtwork
    /// The songs the window lists, to end Undo once one changed here
    /// changes another way.
    let songs: [Song]
    @Environment(\.undoManager) private var undoManager

    func body(content: Content) -> some View {
        content
            // A branch of its own, as a second panel on the window's
            // content, beside Import Songs…', would share its modifiers.
            .background { panel }
            .alert(
                artwork.said?.title ?? "", isPresented: isSaying, presenting: artwork.said
            ) { said in
                buttons(for: said)
            } message: { said in
                Text(said.message)
            }
            .focusedSceneValue(\.songArtwork, artwork)
            .onChange(of: songs) { _, songs in artwork.libraryRead(songs) }
            .onAppear { artwork.undo.open(on: undoManager) }
            .onChange(of: undoManager) { _, undoManager in artwork.undo.open(on: undoManager) }
            .onDisappear { artwork.undo.close() }
    }

    private var panel: some View {
        Color.clear
            .fileImporter(isPresented: isAsking, allowedContentTypes: SongArtwork.types) { answer in
                if let song = artwork.asked { artwork.panelAnswered(answer, for: song) }
                artwork.asked = nil
            }
            .fileDialogMessage(artwork.asked.map { Text(SongArtwork.panelMessage(for: $0)) })
            .fileDialogConfirmationLabel(Text("Choose"))
    }

    @ViewBuilder
    private func buttons(for said: SongArtwork.Said) -> some View {
        switch said {
        case .noArtwork, .unusable:
            Button(SongArtwork.Said.chooseAnother) {
                // On the next turn, once the alert has closed, for the
                // panel to open in its place.
                Task { artwork.asked = said.song }
            }
            .keyboardShortcut(.defaultAction)
            Button(SongArtwork.Said.cancel, role: .cancel) {}
        case .unsaved(let why, let cover, let song):
            if why.canTryAgain {
                Button(SongArtwork.Said.tryAgain) { artwork.tryAgain(cover, for: song) }
                    .keyboardShortcut(.defaultAction)
                Button(SongArtwork.Said.cancel, role: .cancel) {}
            } else {
                Button(SongArtwork.Said.okay, role: .cancel) {}
            }
        }
    }

    private var isAsking: Binding<Bool> {
        Binding {
            artwork.asked != nil
        } set: {
            if !$0 { artwork.asked = nil }
        }
    }

    /// Whether the alert shows; closed, it says nothing more.
    private var isSaying: Binding<Bool> {
        Binding {
            artwork.said != nil
        } set: {
            if !$0 { artwork.said = nil }
        }
    }
}

#if DEBUG
    #Preview("A song file without artwork") {
        let said = SongArtwork.Said.noArtwork(
            file: "Harbor Road.m4a", song: PreviewLibrary.typicalSong)
        return AlertWords(title: said.title, message: said.message, buttons: said.buttons)
    }

    #Preview("A file that isn't a picture") {
        let said = SongArtwork.Said.unusable(
            file: "Poster.png", song: PreviewLibrary.typicalSong, because: .notAPicture)
        return AlertWords(title: said.title, message: said.message, buttons: said.buttons)
    }

    #Preview("A song file whose artwork isn't a picture") {
        let said = SongArtwork.Said.unusable(
            file: "Harbor Road.m4a", song: PreviewLibrary.typicalSong,
            because: .artworkNotAPicture)
        return AlertWords(title: said.title, message: said.message, buttons: said.buttons)
    }

    #Preview("A file that couldn't be read") {
        let said = SongArtwork.Said.unusable(
            file: "Poster.heic", song: PreviewLibrary.typicalSong, because: .unreadable)
        return AlertWords(title: said.title, message: said.message, buttons: said.buttons)
    }

    #Preview("A file the panel couldn't give") {
        let said = SongArtwork.Said.unusable(
            file: nil, song: PreviewLibrary.typicalSong, because: .unreadable)
        return AlertWords(title: said.title, message: said.message, buttons: said.buttons)
    }

    #Preview("Artwork not saved, the disk full") {
        let said = SongArtwork.Said.unsaved(
            .diskFull, cover: nil, song: PreviewLibrary.typicalSong)
        return AlertWords(title: said.title, message: said.message, buttons: said.buttons)
    }

    #Preview("Artwork not saved, the song gone") {
        let said = SongArtwork.Said.unsaved(
            .songGone, cover: nil, song: PreviewLibrary.typicalSong)
        return AlertWords(title: said.title, message: said.message, buttons: said.buttons)
    }
#endif
