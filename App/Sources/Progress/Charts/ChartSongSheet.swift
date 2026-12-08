import SwiftUI

/// The songs with a tempo line, to chart one: a search above the list, as
/// the songs grow with the library. The list holds the focus, so arrows
/// move through it and Return chooses, as a double click does; the
/// search is a click away.
struct ChartSongSheet: View {
    let paths: [String]
    let name: (String) -> String
    let choose: (String) -> Void
    @State private var selection: String?
    @State private var query = ""
    @FocusState private var listIsFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(
        paths: [String], chosen: String?, name: @escaping (String) -> String,
        choose: @escaping (String) -> Void
    ) {
        self.paths = paths
        self.name = name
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
            List(shown, id: \.self, selection: $selection) { path in
                Text(name(path))
            }
            .listStyle(.bordered)
            .contextMenu(forSelectionType: String.self) { _ in
            } primaryAction: { chosen in
                if let path = chosen.first { chart(path) }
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
                .disabled(!shown.contains { $0 == selection })
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    /// Charts `path` and closes the sheet.
    private func chart(_ path: String) {
        choose(path)
        dismiss()
    }

    /// The songs whose names hold what is searched for, all of them before
    /// a search.
    private var shown: [String] {
        let words = query.trimmingCharacters(in: .whitespaces)
        return words.isEmpty ? paths : paths.filter { name($0).localizedStandardContains(words) }
    }
}

#Preview("Choosing a song to chart") {
    ChartSongSheet(
        paths: PreviewLibrary.songs.map(\.relativePath),
        chosen: PreviewLibrary.typicalSong.relativePath,
        name: { path in PreviewLibrary.songs.first { $0.relativePath == path }?.name ?? path },
        choose: { _ in })
}
