import Journal
import SwiftUI

/// The tempo lines, to chart one: each song, with the sections that have
/// a line of their own indented beneath it, and a search above the list,
/// as the songs grow with the library. A section of a song without a line
/// of its own says the song's name too. The list holds the focus, so
/// arrows move through it and Return chooses, as a double click does; the
/// search is a click away.
struct ChartSongSheet: View {
    let lines: [TempoLine]
    let songName: (String) -> String
    let sectionName: (TempoLine) -> String
    let choose: (TempoLine) -> Void
    @State private var selection: TempoLine?
    @State private var query = ""
    @FocusState private var listIsFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(
        lines: [TempoLine], chosen: TempoLine?, songName: @escaping (String) -> String,
        sectionName: @escaping (TempoLine) -> String, choose: @escaping (TempoLine) -> Void
    ) {
        self.lines = lines
        self.songName = songName
        self.sectionName = sectionName
        self.choose = choose
        _selection = State(initialValue: chosen)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose a Song to Chart").font(.title2.bold())
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").accessibilityHidden(true)
                TextField("Search songs", text: $query)
                    .textFieldStyle(.roundedBorder)
            }
            List(shown, id: \.line, selection: $selection) { choice in
                Text(choice.name)
                    .padding(.leading, choice.isIndented ? 16 : 0)
                    .accessibilityLabel(choice.label)
            }
            .listStyle(.bordered)
            .contextMenu(forSelectionType: TempoLine.self) { _ in
            } primaryAction: { chosen in
                if let line = chosen.first { chart(line) }
            }
            .frame(minHeight: 240)
            .focused($listIsFocused)
            // The list takes the keys, not the search, which AppKit makes
            // first responder as the sheet opens; it won't move focus to
            // the list while the list is still being added.
            .task {
                try? await Task.sleep(for: .milliseconds(50))
                listIsFocused = true
            }
            .accessibilityLabel("Songs to chart")
            // After the label, which would otherwise name this too.
            .overlay {
                if shown.isEmpty { Text("No songs match “\(query)”.") }
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Choose") {
                    if let selection { chart(selection) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!shown.contains { $0.line == selection })
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    /// Charts `line` and closes the sheet.
    private func chart(_ line: TempoLine) {
        choose(line)
        dismiss()
    }

    /// The lines whose names hold what is searched for, each section's
    /// with its song's; all of them before a search.
    private var shown: [TempoLineChoice] {
        TempoLineChoice.matching(
            query,
            in: TempoLineChoice.choices(
                for: lines, songName: songName, sectionName: sectionName))
    }
}

#Preview("Choosing a song to chart") {
    ChartSongSheet(
        lines: PreviewLibrary.songs.map { TempoLine(songPath: $0.relativePath, sectionID: nil) },
        chosen: TempoLine(songPath: PreviewLibrary.typicalSong.relativePath, sectionID: nil),
        songName: { path in
            PreviewLibrary.songs.first { $0.relativePath == path }?.name ?? path
        },
        sectionName: { _ in "" }, choose: { _ in })
}

#Preview("Choosing a song or one of its sections") {
    // The first song and its chorus; the second by its solo and bridge,
    // each named with it
    let first = PreviewLibrary.typicalSong.relativePath
    let second = PreviewLibrary.lessFamiliarSong.relativePath
    ChartSongSheet(
        lines: [
            TempoLine(songPath: first, sectionID: nil),
            TempoLine(songPath: first, sectionID: "chorus"),
            TempoLine(songPath: second, sectionID: "solo"),
            TempoLine(songPath: second, sectionID: "bridge"),
        ],
        chosen: TempoLine(songPath: first, sectionID: "chorus"),
        songName: { path in
            PreviewLibrary.songs.first { $0.relativePath == path }?.name ?? path
        },
        sectionName: {
            ["chorus": "Chorus", "solo": "Guitar Solo", "bridge": "Bridge"][$0.sectionID ?? ""]
                ?? ""
        },
        choose: { _ in })
}
