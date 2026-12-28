import AudioEngine
import Journal
import Library
import PracticeVocabulary
import SwiftUI
import Theory

/// Library → Setlists: the person's setlists and the songs in each, in
/// order, to play through one after another.
struct SetlistsView: View {
    @Bindable var model: SetlistsModel
    let songs: [Song]
    /// The songs in the Trash, which Put Back brings back.
    let trashed: [TrashedSong]
    /// What each song is called, listed or gone from the library.
    let names: SongNames
    let play: (ListedSetlist, SetlistRun.Pace) -> Void
    /// Opens the files to import, for a song in a setlist that can't play.
    let importAgain: (_ songName: String) -> Void
    /// Puts a song of a setlist back from the Trash.
    let putBack: (TrashedSong) -> Void
    @State private var naming: NamingSheet?

    /// Naming a new setlist, or renaming one.
    private enum NamingSheet: Identifiable {
        case new
        case rename(ListedSetlist)
        var id: String {
            if case .rename(let setlist) = self { return setlist.id.uuidString }
            return "new"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            list.frame(width: 220)
            Divider()
            detail.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .navigationTitle("Setlists")
        .task { model.refresh() }
        .onChange(of: model.isAskingForNewSetlist, initial: true) { _, isAsking in
            guard isAsking else { return }
            model.isAskingForNewSetlist = false
            naming = .new
        }
        // Only songs that play: a run passes over the rest, so a retune
        // is said from the song before that plays.
        .task(id: SongKeysAsked(songs: listedSongs.map(\.id), times: model.setupsAskedFor)) {
            await model.readSetups(of: listedSongs.filter(\.isPlayable))
        }
        .sheet(item: $naming) { sheet in
            switch sheet {
            case .new:
                NameSheet(title: "New Setlist", initial: "", prompt: "Such as Friday Practice") {
                    model.add(named: $0)
                }
            case .rename(let setlist):
                NameSheet(
                    title: "Rename Setlist", initial: setlist.name,
                    prompt: "Such as Friday Practice"
                ) {
                    model.rename(setlist, to: $0)
                }
            }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Setlists").pageTitleStyle().padding([.top, .horizontal], 16)
            List(model.setlists, selection: $model.selectedID) { setlist in
                Text(setlist.name).tag(setlist.id)
                    .contextMenu {
                        Button("Rename…") { naming = .rename(setlist) }
                        Button("Delete", role: .destructive) { model.remove(setlist) }
                    }
            }
            .accessibilityLabel("Your saved sets")
            // With none yet, the empty state offers it instead. Its key,
            // ⌥⌘N, is File › New Setlist…'s, which works on any screen.
            if !model.setlists.isEmpty {
                Button("New Setlist…", systemImage: "plus") { naming = .new }
                    .padding([.horizontal, .bottom], 16)
            }
        }
    }

    @ViewBuilder private var detail: some View {
        if let setlist = model.selected {
            SetlistDetail(
                model: model, setlist: setlist, songs: songs, trashed: trashed, names: names,
                play: { play(setlist, $0) },
                rename: { naming = .rename(setlist) }, importAgain: importAgain,
                putBack: putBack)
        } else {
            EmptyStateView(
                title: "No Setlists Yet", symbol: "music.note.list",
                message:
                    "A setlist plays songs one after another, each at its own speed and "
                    + "instrument volumes.",
                actions: [.init(title: "New Setlist…") { naming = .new }]
            )
        }
    }

    /// The library's songs a setlist holds.
    private var listedSongs: [Song] { model.listed(in: songs) }
}

/// One setlist's songs in order, with Play Setlist and Add Songs.
private struct SetlistDetail: View {
    let model: SetlistsModel
    let setlist: ListedSetlist
    let songs: [Song]
    let trashed: [TrashedSong]
    /// What each song is called, listed or gone from the library.
    let names: SongNames
    let play: (SetlistRun.Pace) -> Void
    let rename: () -> Void
    let importAgain: (_ songName: String) -> Void
    let putBack: (TrashedSong) -> Void
    @State private var adding = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageHeader(title: setlist.name, role: .pane) {
                Button("Rename…", action: rename)
                Button("Add Songs…", systemImage: "plus") { adding = true }
                Button("Play at Full Speed") { play(.full) }
                    .help("Every song at full speed, as at a gig; their saved speeds are kept")
                    .disabled(playable.isEmpty)
                Button("Play Setlist", systemImage: "play.fill") { play(.saved) }
                    .keyboardShortcut(.defaultAction)
                    .help("Each song at the speed you practice it")
                    .disabled(playable.isEmpty)
            }
            if setlist.songIDs.isEmpty {
                Text("No songs yet. Choose Add Songs, or right-click a song in the sidebar.")
            }
            let changes = model.guitarChanges(along: setlist.songIDs)
            List {
                ForEach(Array(setlist.songIDs.enumerated()), id: \.offset) { index, songID in
                    // In a stack of its own: a preview crashes in SwiftUI's
                    // list when a row's type is an opaque view declared in
                    // the file it previews (App/CLAUDE.md, Previews).
                    HStack { row(index: index, songID: songID, change: changes[index]) }
                }
                .onMove { model.move(in: setlist, from: $0, to: $1) }
            }
            .accessibilityLabel("Songs in \(setlist.name)")
        }
        .padding(16)
        .sheet(isPresented: $adding) {
            AddSongsSheet(songs: songs.filter(\.isPlayable)) { model.append($0, to: setlist) }
        }
    }

    /// The guitar first, what changes from the song before ("Retune to
    /// Drop D, capo on 1") or as it stays, then the key and tempo.
    private func setup(_ row: SetlistsModel.Row, change: String?) -> some View {
        HStack(spacing: 12) {
            if let change {
                Label(change, systemImage: "tuningfork")
            } else if row.guitar != GuitarSetup() {
                Text("Guitar: \(row.guitar.described)")
            }
            if let line = row.line { Text(line).monospacedDigit() }
        }
        .font(.callout)
    }

    private var playable: [Song] {
        setlist.songIDs.compactMap { songID in
            songs.first { $0.id == songID && $0.isPlayable }
        }
    }

    /// A song of the setlist, with its setup and what the guitar needs
    /// changed from the song before (`change`); one that can't play says
    /// why and offers to put it back from the Trash, or else to import it
    /// again, and Play Setlist passes over it.
    private func row(index: Int, songID: SongID, change: String?) -> some View {
        let song = songs.first { $0.id == songID }
        let inTrash = song == nil ? trashed.first { $0.id == songID } : nil
        let name = names[songID]
        let canPlay = song?.isPlayable == true
        return HStack {
            HStack(alignment: .firstTextBaseline) {
                Text("\(index + 1)").monospacedDigit()
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                    if canPlay, let row = model.rows[songID] {
                        setup(row, change: change)
                    }
                }
                Spacer()
                if inTrash != nil {
                    Label("In the Trash", systemImage: "trash")
                } else if !canPlay {
                    Label(
                        song == nil ? "Not in the library" : "Can't play",
                        systemImage: "exclamationmark.triangle")
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAction(named: "Move Up") { model.move(in: setlist, at: index, by: -1) }
            .accessibilityAction(named: "Move Down") { model.move(in: setlist, at: index, by: 1) }
            .accessibilityAction(named: "Remove from Setlist") {
                model.removeSong(at: index, from: setlist)
            }
            if let inTrash {
                Button("Put Back") { putBack(inTrash) }
            } else if !canPlay {
                Button("Import Again…") { importAgain(name) }
            }
        }
        // The separator runs the row's width, not from its first text.
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .contextMenu {
            Button("Move Up") { model.move(in: setlist, at: index, by: -1) }
            Button("Move Down") { model.move(in: setlist, at: index, by: 1) }
            Button("Remove from Setlist", role: .destructive) {
                model.removeSong(at: index, from: setlist)
            }
        }
    }
}

/// Choosing songs to add, in the order they are ticked.
private struct AddSongsSheet: View {
    let songs: [Song]
    let add: ([Song]) -> Void
    @State private var chosen: [Song.ID] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add Songs").sheetTitleStyle()
            List(songs) { song in
                Toggle(
                    song.name,
                    isOn: Binding(
                        get: { chosen.contains(song.id) },
                        set: { on in
                            if on {
                                chosen.append(song.id)
                            } else {
                                chosen.removeAll { $0 == song.id }
                            }
                        }))
            }
            .frame(minHeight: 240)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add") {
                    add(chosen.compactMap { id in songs.first { $0.id == id } })
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(chosen.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 380)
    }
}

#Preview("No setlists yet") {
    setlistsPreview(PreviewLibrary.empty())
}

#Preview("A setlist, a song's stems gone") {
    setlistsPreview(PreviewLibrary.practiced()) { model in
        model.add(named: "Warm-up Set", songs: Array(PreviewLibrary.playableSongs.prefix(2)))
        model.add(named: "Friday Night", songs: PreviewLibrary.songs)
    }
}

#Preview("A setlist, dark") {
    setlistsPreview(PreviewLibrary.practiced()) { model in
        model.add(named: "Friday Night", songs: PreviewLibrary.playableSongs)
    }
    .preferredColorScheme(.dark)
}

#Preview("A new setlist, no songs yet") {
    setlistsPreview(PreviewLibrary.practiced()) { model in
        model.add(named: "Friday Night", songs: PreviewLibrary.playableSongs)
        model.add(named: "Saturday")
    }
}

#Preview("Long names, a song no longer in the library") {
    let library = PreviewLibrary.songs.filter { $0.id != PreviewLibrary.typicalSong.id }
    return setlistsPreview(PreviewLibrary.practiced(), songs: library) { model in
        model.add(
            named: "Songs for the Open Mic at the Village Hall, Second Set",
            songs: PreviewLibrary.songs)
    }
}

#Preview("A song in the Trash") {
    let typical = PreviewLibrary.typicalSong
    let library = PreviewLibrary.songs.filter { $0.id != typical.id }
    let inTrash = TrashedSong(
        id: typical.id, title: typical.name, since: .now,
        folder: URL(filePath: "/Trash/\(typical.id.uuid)"))
    return setlistsPreview(PreviewLibrary.practiced(), songs: library, trashed: [inTrash]) {
        $0.add(named: "Friday Night", songs: PreviewLibrary.playableSongs)
    }
}

/// Setlists for `library`'s person after `make` adds some, with `songs`
/// as the library's (all the sample songs when nil) and `trashed` in the
/// Trash, in the main window.
@MainActor
private func setlistsPreview(
    _ library: PreviewLibrary, songs: [Song]? = nil, trashed: [TrashedSong] = [],
    _ make: (SetlistsModel) -> Void = { _ in }
) -> some View {
    let model = SetlistsModel(
        for: library.person, journal: library.journal, problems: library.problems.owned(by: nil))
    let other = setUpPreviewSongs(in: library)
    model.refresh()
    make(model)
    return SetlistsView(
        model: model,
        songs: (songs ?? PreviewLibrary.songs).map { $0.id == other.id ? other : $0 },
        trashed: trashed, names: PreviewLibrary.names, play: { _, _ in }, importAgain: { _ in },
        putBack: { _ in }
    )
    .frame(width: 900, height: 560)
}

/// Sets the sample songs up for `library`'s person: the typical song
/// slowed and raised from G to A, and the less familiar one lowered a half
/// step in a key not found yet; the rest as recorded. Gives the less
/// familiar one as recorded in Drop D, the band's capo at 2.
@MainActor
private func setUpPreviewSongs(in library: PreviewLibrary) -> Song {
    let (typical, other) = (PreviewLibrary.typicalSong, PreviewLibrary.lessFamiliarSong)
    library.problems.attempt(.couldNot("set up the preview's songs")) {
        guard let person = library.person else { return }
        var slowedAndRaised = SongSettings()
        slowedAndRaised.speed = 0.85
        slowedAndRaised.keyShift = .up(2)
        try library.journal.setSongSettings(slowedAndRaised, of: typical.id, for: person, at: .now)
        try library.journal.chooseKey(
            ModalScale(home: PitchClass(7), mode: .ionian), ofSong: typical.id)
        var lowered = SongSettings()
        lowered.keyShift = .down(1)
        try library.journal.setSongSettings(lowered, of: other.id, for: person, at: .now)
    }
    return other.setting(\.tuning, to: SongTuning(tuning: .dropD, recordedCapo: 2))
}
