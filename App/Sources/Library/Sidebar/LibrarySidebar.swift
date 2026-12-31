import Journal
import Library
import PracticeVocabulary
import SwiftUI

/// The main window's sidebar (HIG, *Sidebars*): the screens, then the
/// songs by how they're going and the Trash, with who's practicing above
/// and Settings… below.
struct LibrarySidebar<SongMenu: View>: View {
    /// What the sidebar shows chosen, and what choosing one does.
    let selection: Binding<SidebarItem?>
    /// The songs in the sidebar's groups, in order (`SongStatusModel`).
    let groups: [(title: String, songs: [Song])]
    let trashed: [TrashedSong]
    /// The songs still to import, Import's badge.
    let songsToImport: Int
    let people: PeopleModel
    let addPerson: () -> Void
    let putBack: (TrashedSong) -> Void
    /// What Space does while the sidebar has the keys.
    let space: () -> KeyPress.Result
    /// A song row's menu.
    @ViewBuilder let songMenu: (Song) -> SongMenu

    var body: some View {
        List(selection: selection) {
            Section("Practice") {
                Label("Play", systemImage: "guitars")
                    .tag(SidebarItem.play)
                Label("Today", systemImage: "sun.max")
                    .tag(SidebarItem.today)
                Label("Progress", systemImage: "chart.line.uptrend.xyaxis")
                    .tag(SidebarItem.progress)
                Label("Journal", systemImage: "book.closed")
                    .tag(SidebarItem.journal)
            }
            Section("Library") {
                Label("Import", systemImage: "square.and.arrow.down")
                    .badge(songsToImport)
                    .tag(SidebarItem.importSongs)
                Label("Setlists", systemImage: "music.note.list")
                    .tag(SidebarItem.setlists)
            }
            Section("Learn") {
                Label("Theory and Cards", systemImage: "books.vertical")
                    .tag(SidebarItem.learn)
                Label("Daily Quiz", systemImage: "checklist")
                    .tag(SidebarItem.quiz)
            }
            ForEach(groups, id: \.title) { group in
                Section(group.title) {
                    ForEach(group.songs) { song in
                        SongRow(song: song)
                            .tag(SidebarItem.song(song.id))
                            .contextMenu { songMenu(song) }
                    }
                }
            }
            TrashSection(songs: trashed, putBack: putBack)
            #if DEBUG
                if UITestFaintText.isAsked { UITestFaintSidebarRows() }
            #endif
        }
        .accessibilityIdentifier("Songs")
        .accessibilityLabel("Songs")
        // The list takes the space bar for itself (type-select), which would
        // hide the Playback menu's shortcut right after choosing a song or
        // a page.
        .onKeyPress(.space) { space() }
        // Bars, not insets: the rows scroll under them behind the scroll
        // edge effect, never text over text.
        .safeAreaBar(edge: .top) {
            PersonMenu(model: people, add: addPerson)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaBar(edge: .bottom) {
            // At the foot of the sidebar, as in the approved design; also
            // in the app menu with ⌘,.
            SettingsLink {
                // The label color, as the person's name above: the glass
                // draws a borderless button's own gray at 4.4:1.
                Label("Settings…", systemImage: "gearshape")
                    .foregroundStyle(Color.primary)
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // Nearly opaque, as the top's is: a soft edge leaves a row's words
        // showing faintly behind the link's.
        .scrollEdgeEffectStyle(.hard, for: .bottom)
        .navigationTitle("Library")
        .navigationSplitViewColumnWidth(min: SidebarWidth.least, ideal: SidebarWidth.ideal)
    }
}

/// The library sidebar's widths, whatever its song menu.
enum SidebarWidth {
    /// The narrowest it goes.
    static let least: CGFloat = 200
    /// Its width as the window first shows it, which the room for the
    /// session's mixer counts beside it until the sidebar is laid out.
    static let ideal: CGFloat = 240
}

/// The sidebar at its width in the window's first size, `groups` listed
/// and `trashed` in the Trash, a song chosen.
@MainActor
private func sidebarPreview(
    groups: [(title: String, songs: [Song])], trashed: [TrashedSong] = []
) -> some View {
    LibrarySidebar(
        selection: .constant(.song(PreviewLibrary.typicalSong.id)), groups: groups,
        trashed: trashed, songsToImport: 0, people: .preview(["Sam", "Ms. Lee"]),
        addPerson: {}, putBack: { _ in }, space: { .ignored },
        songMenu: { _ in Button("Rename…") {} }
    )
    .listStyle(.sidebar)
    .frame(width: 240, height: 720)
}

#Preview("Songs by how they're going, one in the Trash") {
    sidebarPreview(
        groups: [
            (title: "Working On", songs: [PreviewLibrary.typicalSong]),
            (
                title: "Songs",
                songs: [
                    PreviewLibrary.lessFamiliarSong, PreviewLibrary.longTitleSong,
                    PreviewLibrary.stemsDeletedSong,
                ]
            ),
        ],
        trashed: [
            TrashedSong(
                id: SongID(), title: "Night Drive", since: .now,
                folder: URL(filePath: "/.Trash/Night Drive"))
        ])
}

#Preview("No songs yet, dark") {
    sidebarPreview(groups: [])
        .preferredColorScheme(.dark)
}
