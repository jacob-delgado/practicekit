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
    /// Where Choose Artwork… stands: one song at a time, from the panel
    /// to its cover saved or what's said about it.
    enum Mode: Equatable {
        /// Nothing under way: Choose Artwork… can ask.
        case idle
        /// The panel asks for `song`'s artwork.
        case asking(Song)
        /// The file chosen for `song` is read, and its cover saved.
        case saving(Song)
        /// An alert says why a file gave no cover, or it wasn't saved.
        case saying(Said)
    }

    /// What an alert says, while it does.
    enum Said: Equatable {
        /// `file`, a song file chosen for `song`, has no artwork.
        case noArtwork(file: String, song: Song)
        /// `file`, chosen for `song`, gives no cover, `because`: nil
        /// where the panel couldn't give the file.
        case unusable(file: String?, song: Song, because: ChosenArtwork.Unusable)
        /// `cover`, or none, wasn't saved as `song`'s, `because`.
        case unsaved(SongImporter.ArtworkFailure, cover: Data?, song: Song)

        /// The song the file was chosen for.
        var song: Song {
            switch self {
            case .noArtwork(_, let song), .unusable(_, let song, _), .unsaved(_, _, let song): song
            }
        }
    }

    /// What Put Back did for a song whose cover wasn't saved as it was in
    /// the Trash.
    enum PutBack {
        /// It is back in the library.
        case putBack
        /// It stayed in the Trash, which the window says why.
        case notPutBack
        /// The window's Trash doesn't list it: moved there in Finder
        /// since the library was read.
        case notListed
    }

    /// What Edit › Undo and Redo name a change of a song's artwork.
    static let changeName = "Artwork Change"

    /// Where Choose Artwork… stands.
    private(set) var mode = Mode.idle
    /// Edit › Undo and Redo Artwork Change, while the window shows.
    @ObservationIgnored let undo = UndoOffers()
    /// Every cover written here, one after another in the order asked.
    @ObservationIgnored private let writes: ChosenArtwork.Writes
    /// How many writes asked here haven't been kept as left yet.
    @ObservationIgnored private var writesUnkept = 0
    /// How many Undo and Redo steps were taken here, for a choice to
    /// tell whether one was taken as its cover was written.
    @ObservationIgnored private var stepsTaken = 0
    @ObservationIgnored private let show: (SongID) -> Void
    @ObservationIgnored private let putBack: (SongID) -> PutBack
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
    /// `show` as its change is undone or redone, and taking one out of
    /// the Trash with `putBack` to save its cover.
    init(
        library: LibraryLocation, show: @escaping (SongID) -> Void,
        putBack: @escaping (SongID) -> PutBack
    ) {
        writes = ChosenArtwork.Writes(ChosenArtwork(library: library))
        self.show = show
        self.putBack = putBack
    }

    /// The song whose artwork the panel asks for, while it does.
    var asked: Song? {
        if case .asking(let song) = mode { song } else { nil }
    }

    /// What an alert says, while it does.
    var said: Said? {
        if case .saying(let said) = mode { said } else { nil }
    }

    /// Whether Choose Artwork… can ask now: not while the panel or an
    /// alert shows, nor while a file chosen is saved, which a second
    /// would race.
    var canAsk: Bool { mode == .idle }

    /// Opens the panel for `song`'s artwork, if Choose Artwork… can ask.
    func ask(for song: Song) {
        guard canAsk else { return }
        mode = .asking(song)
    }

    /// The panel closed: with nothing chosen, nothing under way.
    func panelClosed() {
        if case .asking = mode { mode = .idle }
    }

    /// The alert closed: nothing more to say.
    func alertClosed() {
        if case .saying = mode { mode = .idle }
    }

    /// The files the panel offers: every picture ImageIO reads, and song
    /// files, as Import Songs… takes them. Only pictures: a kind ImageIO
    /// reads that isn't one would be offered, then refused.
    static let types: [UTType] = {
        let pictures = (CGImageSourceCopyTypeIdentifiers() as? [String] ?? [])
            .compactMap { UTType($0) }
            .filter { $0.conforms(to: .image) }
        return pictures + [.audio, .movie]
    }()

    /// What the panel says over its files.
    static func panelMessage(for song: Song) -> String {
        "Choose a picture, or a song file that has artwork, for “\(song.name)”."
    }

    /// Takes the cover `file` gives as `song`'s, or says why it can't.
    func choose(_ file: URL, for song: Song) {
        mode = .saving(song)
        Task {
            let cover: Data
            let isReachable = file.startAccessingSecurityScopedResource()
            defer { if isReachable { file.stopAccessingSecurityScopedResource() } }
            do throws(ChosenArtwork.Unusable) {
                cover = try await ChosenArtwork.cover(from: file)
            } catch .noArtwork {
                mode = .saying(.noArtwork(file: file.lastPathComponent, song: song))
                return
            } catch {
                mode = .saying(.unusable(file: file.lastPathComponent, song: song, because: error))
                return
            }
            await save(cover, for: song)
        }
    }

    /// What the panel answered for the song it asked about: its file, or
    /// a failure to open it, said as a file that couldn't be read.
    func panelAnswered(_ answer: Result<URL, any Error>) {
        guard let song = asked else { return }
        switch answer {
        case .success(let file): choose(file, for: song)
        case .failure:
            mode = .saying(.unusable(file: nil, song: song, because: .unreadable))
        }
    }

    /// The alert's `answer` to `said`.
    func answer(_ answer: Said.Answer, to said: Said) {
        switch answer {
        case .chooseAnother, .chooseAFile:
            // On the next turn, once the alert has closed, for the panel
            // to open in its place.
            Task { ask(for: said.song) }
        case .tryAgain:
            if case .unsaved(_, let cover, let song) = said { saveAgain(cover, for: song) }
        case .putBack:
            if case .unsaved(_, let cover, let song) = said { putBackAndSave(cover, for: song) }
        case .cancel, .okay:
            // Nothing more: the alert closes.
            break
        }
    }

    /// Ends Undo and Redo here once a song changed here was listed with
    /// another cover written since, or isn't listed at all. A list read
    /// while a write here is under way is left for the one read after
    /// it, as the cover it wrote isn't kept as left yet.
    func libraryRead(_ songs: [Song]) {
        guard writesUnkept == 0 else { return }
        for (id, left) in left {
            let listed = songs.first { $0.id == id }
            guard let listed else { return endUndo() }
            guard let cover = listed.coverArt, cover != left.cover else { continue }
            if (cover.written ?? .distantFuture) > left.since { return endUndo() }
        }
    }

    /// Saves `cover`, or none, as `song`'s again, for the alert's Try
    /// Again.
    private func saveAgain(_ cover: Data?, for song: Song) {
        mode = .saving(song)
        Task { await save(cover, for: song) }
    }

    /// Takes `song` out of the Trash, then saves `cover` as its. One the
    /// window's Trash doesn't list yet is tried as it is while the
    /// library is read again, which says it is in the Trash once more,
    /// listed there by then.
    private func putBackAndSave(_ cover: Data?, for song: Song) {
        switch putBack(song.id) {
        case .putBack:
            saveAgain(cover, for: song)
        case .notPutBack:
            // The window says why it stayed in the Trash.
            break
        case .notListed:
            NotificationCenter.default.post(name: .libraryChanged, object: nil)
            saveAgain(cover, for: song)
        }
    }

    /// Puts `cover`, or none, in as `song`'s, and offers putting back the
    /// one it replaced, unless Undo or Redo stepped as it was written:
    /// that step's cover went on the disk after it, so an Undo of this
    /// one would put back a cover over the wrong one, and would end the
    /// Redo the step offered.
    private func save(_ cover: Data?, for song: Song) async {
        let stepsBefore = stepsTaken
        switch await write(cover, for: song).value {
        case .success(let replaced):
            mode = .idle
            guard stepsTaken == stepsBefore else { return }
            offerStep(song, to: replaced, from: cover)
        case .failure(let failure):
            mode = .saying(.unsaved(failure, cover: cover, song: song))
        }
    }

    /// Writes `cover`, or none, as `song`'s, after every write asked here
    /// before it, keeping it as left once written; the cover it replaced
    /// comes back.
    private func write(
        _ cover: Data?, for song: Song
    ) -> Task<Result<Data?, SongImporter.ArtworkFailure>, Never> {
        let write = writes.replaceCover(of: song.id, with: cover)
        writesUnkept += 1
        return Task {
            defer { writesUnkept -= 1 }
            let change = await write.value
            if case .success(let change) = change { saved(song, as: change.cover) }
            return change.map(\.replaced)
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
    /// while the undo manager is stepping, and the write asked at once,
    /// so steps taken quickly land in the order taken; the song shown,
    /// as what changed is seen there.
    private func step(_ song: Song, to cover: Data?, from current: Data?) {
        stepsTaken += 1
        offerStep(song, to: current, from: cover)
        show(song.id)
        let write = write(cover, for: song)
        Task {
            if case .failure(let failure) = await write.value {
                endUndo()
                mode = .saying(.unsaved(failure, cover: cover, song: song))
            }
        }
    }

    /// `song`'s cover changed here to `cover`: kept as it was left, read
    /// again by every window, and said to VoiceOver.
    private func saved(_ song: Song, as cover: CoverArtFile?) {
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
    /// An answer the alert offers.
    enum Answer: String {
        case chooseAnother = "Choose Another File…"
        case chooseAFile = "Choose a File…"
        case tryAgain = "Try Again"
        case putBack = "Put Back"
        case cancel = "Cancel"
        case okay = "OK"

        /// The button's role: Cancel's and OK's close the alert alone.
        var role: ButtonRole? {
            switch self {
            case .cancel, .okay: .cancel
            case .chooseAnother, .chooseAFile, .tryAgain, .putBack: nil
            }
        }
    }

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
        case .unsaved(let why, _, let song): ChosenArtwork.unsaved(why, of: song.name)
        }
    }

    /// The alert's answers, the default first: another file to choose,
    /// Put Back for a song in the Trash, or Try Again where it can work,
    /// and Cancel; OK alone where nothing can.
    var answers: [Answer] {
        switch self {
        case .unusable(_, _, .unreadable): [.chooseAFile, .cancel]
        case .noArtwork, .unusable: [.chooseAnother, .cancel]
        case .unsaved(.songInTheTrash, _, _): [.putBack, .cancel]
        case .unsaved(let why, _, _): why.canTryAgain ? [.tryAgain, .cancel] : [.okay]
        }
    }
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
                ForEach(said.answers, id: \.self) { answer in
                    Button(answer.rawValue, role: answer.role) {
                        artwork.answer(answer, to: said)
                    }
                    .keyboardShortcut(
                        answer == said.answers.first && answer.role == nil ? .defaultAction : nil)
                }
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
                artwork.panelAnswered(answer)
            }
            .fileDialogMessage(artwork.asked.map { Text(SongArtwork.panelMessage(for: $0)) })
            .fileDialogConfirmationLabel(Text("Choose"))
    }

    /// Whether the panel shows; closed, nothing is asked.
    private var isAsking: Binding<Bool> {
        Binding {
            artwork.asked != nil
        } set: {
            if !$0 { artwork.panelClosed() }
        }
    }

    /// Whether the alert shows; closed, it says nothing more.
    private var isSaying: Binding<Bool> {
        Binding {
            artwork.said != nil
        } set: {
            if !$0 { artwork.alertClosed() }
        }
    }
}

#if DEBUG
    /// `said`'s words, as its alert shows them.
    @MainActor
    private func words(_ said: SongArtwork.Said) -> some View {
        AlertWords(title: said.title, message: said.message, buttons: said.answers.map(\.rawValue))
    }

    #Preview("A song file without artwork") {
        words(.noArtwork(file: "Harbor Road.m4a", song: PreviewLibrary.typicalSong))
    }

    #Preview("A file that isn't a picture") {
        words(
            .unusable(file: "Poster.png", song: PreviewLibrary.typicalSong, because: .notAPicture))
    }

    #Preview("A song file whose artwork isn't a picture") {
        words(
            .unusable(
                file: "Harbor Road.m4a", song: PreviewLibrary.typicalSong,
                because: .artworkNotAPicture))
    }

    #Preview("A file that couldn't be read") {
        words(
            .unusable(file: "Poster.heic", song: PreviewLibrary.typicalSong, because: .unreadable))
    }

    #Preview("A file the panel couldn't give") {
        words(.unusable(file: nil, song: PreviewLibrary.typicalSong, because: .unreadable))
    }

    #Preview("Artwork not saved, the disk full") {
        words(.unsaved(.diskFull, cover: nil, song: PreviewLibrary.typicalSong))
    }

    #Preview("Artwork not saved, the song in the Trash") {
        words(.unsaved(.songInTheTrash, cover: nil, song: PreviewLibrary.typicalSong))
    }

    #Preview("Artwork not saved, the song gone") {
        words(.unsaved(.songGone, cover: nil, song: PreviewLibrary.typicalSong))
    }
#endif
