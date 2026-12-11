import Library
import SwiftUI

/// Every playable song and its sections, to choose what to work on today:
/// a whole song, or one section of it, a verse or a chorus (docs/design.md,
/// *Today*: "a picker of every playable song and its sections").
struct SongPickerSheet: View {
    let songs: [Song]
    let choose: (String, SongSection?) -> Void
    /// A song's parts that can be chosen: its confirmed sections, as kept
    /// beside it.
    var parts: (Song) -> [SongSection] = {
        SongSections.peek(from: $0.folder).all.filter(\.isConfirmed)
    }
    @Environment(\.dismiss) private var dismiss
    @State private var sections: [Song.ID: [SongSection]] = [:]
    @State private var selection: Choice?

    /// A row: a song, or one of its sections.
    private struct Choice: Hashable {
        let path: String
        let sectionID: UUID?
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose a Song or a Section").font(.title2.bold())
            if songs.isEmpty {
                Text(
                    "No song can play yet: import one, or import again a song whose separated tracks are missing. Drills don't need a song."
                )
                .fixedSize(horizontal: false, vertical: true)
            } else {
                List(selection: $selection) {
                    ForEach(songs) { song in
                        Label {
                            Text(song.name)
                        } icon: {
                            CoverArtView(url: song.coverArt, fallbackSymbol: "music.note", size: 18)
                        }
                        .tag(Choice(path: song.relativePath, sectionID: nil))
                        ForEach(sections[song.id] ?? []) { part in
                            Text(part.name)
                                .padding(.leading, 26)
                                .accessibilityLabel("\(song.name), \(part.name)")
                                .tag(Choice(path: song.relativePath, sectionID: part.id))
                        }
                    }
                }
                // A double-click chooses, as in a Mac chooser.
                .contextMenu(forSelectionType: Choice.self) { _ in
                } primaryAction: { chosen in
                    if let choice = chosen.first { finish(choosing: choice) }
                }
                .frame(minHeight: 240)
                .accessibilityLabel("Songs to choose from")
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Done") {
                    if let selection { finish(choosing: selection) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(selection == nil)
            }
        }
        .padding(20)
        .frame(width: 420)
        .task {
            sections = songs.reduce(into: [:]) { sections, song in
                sections[song.id] = parts(song)
            }
        }
    }

    /// Works on `choice`, the song or its section, and closes.
    private func finish(choosing choice: Choice) {
        let part = songs.first { $0.relativePath == choice.path }
            .flatMap { sections[$0.id] }?
            .first { $0.id == choice.sectionID }
        choose(choice.path, part)
        dismiss()
    }
}

#Preview("Songs and their sections") {
    SongPickerSheet(
        songs: PreviewLibrary.playableSongs, choose: { _, _ in },
        parts: { song in
            guard song == PreviewLibrary.typicalSong else { return [] }
            return [
                SongSection(name: "Verse", start: 12, end: 41),
                SongSection(name: "Chorus", start: 41, end: 63),
            ]
        })
}

#Preview("No song can play yet") {
    SongPickerSheet(songs: [], choose: { _, _ in })
}
