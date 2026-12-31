import Library
import PracticeVocabulary
import SwiftUI

/// Every playable song and its sections, to choose what to work on today:
/// a whole song, or one section of it, a verse or a chorus (docs/design.md,
/// *Today*: "a picker of every playable song and its sections").
struct SongPickerSheet: View {
    let songs: [Song]
    let choose: (SongID, SongSection?) -> Void
    /// The parts of songs that can be chosen, by song: their confirmed
    /// sections, as read.
    let parts: [SongID: [SongSection]]
    /// Reads the parts again, as the sheet opens.
    let readParts: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Choice?

    /// A row: a song, or one of its sections.
    private struct Choice: Hashable {
        let song: SongID
        let sectionID: SectionID?
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose a Song or a Section").sheetTitleStyle()
            if songs.isEmpty {
                Text(
                    "No song can play yet: import one, or import again a song whose separated tracks are missing. Drills don't need a song."
                )
                .fixedSize(horizontal: false, vertical: true)
            } else {
                List(selection: $selection) {
                    ForEach(songs) { song in
                        // The cover beside the name's element, not in it as
                        // a Label holds it: the audit measures an element's
                        // whole frame, and the cover's square, 2.9:1 against
                        // the list, failed the name's contrast, 11:1 alone.
                        // A song with no cover shows the note alone, as the
                        // sidebar lists it: one look for one meaning, where
                        // the gray tile read 1.9:1 against the light list.
                        HStack(alignment: .top, spacing: 8) {
                            CoverArtView(
                                cover: song.coverArt, fallbackSymbol: "music.note", size: 18,
                                fallback: .alone)
                            Text(song.name)
                        }
                        .tag(Choice(song: song.id, sectionID: nil))
                        ForEach(parts[song.id] ?? []) { part in
                            // Past its song's title, so it reads as one of
                            // it, as the tempo chart's chooser sets it.
                            Text(part.name)
                                .padding(.leading, 48)
                                .accessibilityLabel("\(song.name), \(part.name)")
                                .tag(Choice(song: song.id, sectionID: part.id))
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
        .task { readParts() }
    }

    /// Works on `choice`, the song or its section, and closes.
    private func finish(choosing choice: Choice) {
        let part = songs.first { $0.id == choice.song }
            .flatMap { parts[$0.id] }?
            .first { $0.id == choice.sectionID }
        choose(choice.song, part)
        dismiss()
    }
}

#Preview("Songs and their sections") {
    SongPickerSheet(
        songs: PreviewLibrary.playableSongs, choose: { _, _ in },
        parts: [
            PreviewLibrary.typicalSong.id: [
                SongSection(name: "Verse", start: 12, end: 41),
                SongSection(name: "Chorus", start: 41, end: 63),
            ]
        ], readParts: {})
}

#Preview("No song can play yet") {
    SongPickerSheet(songs: [], choose: { _, _ in }, parts: [:], readParts: {})
}
