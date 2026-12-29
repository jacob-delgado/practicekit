import Journal
import Library
import Practice
import PracticeVocabulary
import SwiftUI
import Theory

/// The player for one song, its model made once for as long as the song
/// shows. SwiftUI runs a view's init on every redraw of its parent, so a
/// model made there was made, and dropped, on each: a sidebar change, a
/// notice or a sheet made another, reading the song again on the main
/// thread. Its host keys it by the song (`.id(song.id)`), so another song
/// makes a model of its own, and so does someone else chosen, as the
/// detail column is built anew for them.
struct SongPlayer: View {
    @State private var model: PlayerModel?
    /// The preferences of whoever practices, which the player follows; a
    /// preview without them plays as the defaults are.
    @Environment(PreferencesModel.self) private var preferences: PreferencesModel?
    private let makeModel: @MainActor (PreferencesModel) -> PlayerModel
    private let player: @MainActor (PlayerModel) -> PlayerView
    private let title: String

    /// The player for `song`, from its separated tracks, `stems`, set up
    /// as `person`, the person practicing, keeps it, its takes those of
    /// `practicing`, the same person, their rows kept through `takeRows`;
    /// the rest as ``PlayerView`` takes them.
    init(
        song: Song, stems: StemFiles, journal: Journal, problems: LibraryProblems,
        person: Person?, practicing: LibraryProblems.Owner?,
        takeRows: TakeRows, recordsPlaying: Bool = true,
        guitarOff: Bool = false, part: SongFocus.Part? = nil,
        mixerShown: Binding<Bool>? = nil,
        importAgain: ((_ songName: String) -> Void)? = nil,
        loaded: ((PlayerModel.Phase) -> Void)? = nil,
        closing: ((PlayerModel) -> Void)? = nil,
        learn: ((ModalScale) -> Void)? = nil, practice: (() -> Void)? = nil
    ) {
        title = song.name
        makeModel = { preferences in
            PlayerModel(
                song: song, stems: stems, journal: journal, problems: problems,
                person: person, practicing: practicing, takeRows: takeRows,
                preferences: preferences)
        }
        player = { model in
            PlayerView(
                model: model, librarySong: song, recordsPlaying: recordsPlaying,
                guitarOff: guitarOff, part: part, mixerShown: mixerShown,
                importAgain: importAgain, loaded: loaded, closing: closing, learn: learn,
                practice: practice)
        }
    }

    var body: some View {
        if let model {
            player(model)
        } else {
            // Shown for the moment before the model is made, titled as the
            // player will be, so the window's name doesn't change twice.
            Color.clear
                .navigationTitle(title)
                .onAppear { model = makeModel(preferences ?? PreferencesModel()) }
        }
    }
}

#if DEBUG
    #Preview("The sample song, its model made as it shows") {
        let library = PreviewLibrary.empty()
        let song = PreviewLibrary.typicalSong
        SongPlayer(
            song: song, stems: PreviewLibrary.stems(in: song.folder),
            journal: library.journal, problems: library.problems, person: library.person,
            practicing: PreviewLibrary.practicing, takeRows: .onDisk()
        )
        .frame(width: 900, height: 600)
    }
#endif
