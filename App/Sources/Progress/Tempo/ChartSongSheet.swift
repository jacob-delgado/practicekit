import Journal
import SwiftUI

/// The tempo lines, to chart one, listed as Today's chooser lists songs and
/// their parts: each song, which charts its whole, with its sections
/// indented beneath it. A song without a line of its own is listed above
/// its sections all the same, saying so, and can't be chosen. A search
/// field above the list, as the songs grow with the library. The list
/// holds the focus, so arrows move through it and Return chooses, as a
/// double click does; the search is a click or Edit → Find… (⌘F) away.
struct ChartSongSheet: View {
    let choices: [TempoLineChoice]
    /// A song's cover art, by its path.
    let coverArt: (String) -> URL?
    let choose: (TempoLine) -> Void
    @State private var selection: TempoLine?
    @State private var query = ""
    @State private var searchFocusRequests = 0
    @FocusState private var listIsFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(
        choices: [TempoLineChoice], chosen: TempoLine?, coverArt: @escaping (String) -> URL?,
        choose: @escaping (TempoLine) -> Void
    ) {
        self.choices = choices
        self.coverArt = coverArt
        self.choose = choose
        _selection = State(initialValue: chosen)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose a Song or a Section").font(.title2.bold())
            SearchField(
                prompt: "Search songs and sections", text: $query,
                focusRequests: searchFocusRequests)
            List(shown, id: \.line, selection: $selection) { choice in
                Group {
                    if choice.isSection {
                        // Past its song's title, so it reads as one of it.
                        Text(choice.name)
                            .padding(.leading, 48)
                            .accessibilityLabel(choice.label)
                    } else {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(choice.name)
                                if !choice.isChoosable { Text(Self.noLineYet).font(.callout) }
                            }
                        } icon: {
                            CoverArtView(
                                url: coverArt(choice.line.songPath), fallbackSymbol: "music.note",
                                size: 18)
                        }
                    }
                }
                .selectionDisabled(!choice.isChoosable)
            }
            .listStyle(.bordered)
            .contextMenu(forSelectionType: TempoLine.self) { _ in
            } primaryAction: { chosen in
                if let line = chosen.first, isChoosable(line) { chart(line) }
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
            .accessibilityLabel("Songs and sections to chart")
            // After the label, which would otherwise name this too.
            .overlay {
                if shown.isEmpty { Text("Nothing matches “\(query)”.") }
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Choose") {
                    if let selection { chart(selection) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!(selection.map(isChoosable) ?? false))
            }
        }
        .padding(20)
        .frame(width: 420)
        .focusedSceneValue(\.findInFront, FindInFront { searchFocusRequests += 1 })
    }

    /// Beneath a song without a line of its own.
    private static var noLineYet: String {
        "The whole song isn't \(AppSettings.rules.cleanToPass) clean in a row yet."
    }

    /// Charts `line` and closes the sheet.
    private func chart(_ line: TempoLine) {
        choose(line)
        dismiss()
    }

    /// Whether `line` shows, and has a line to chart.
    private func isChoosable(_ line: TempoLine) -> Bool {
        shown.contains { $0.line == line && $0.isChoosable }
    }

    /// The rows whose names hold what is searched for, each section's with
    /// its song's; all of them before a search.
    private var shown: [TempoLineChoice] {
        TempoLineChoice.matching(query, in: choices)
    }
}

#if DEBUG
    extension ChartSongSheet {
        /// The sheet for the preview library's songs, those of `lines`,
        /// with `sections` named, starting where given.
        fileprivate static func preview(
            _ lines: [TempoLine], chosen: TempoLine?,
            sections: [String: (name: String, start: String)] = [:]
        ) -> ChartSongSheet {
            ChartSongSheet(
                choices: TempoLineChoice.choices(
                    for: lines,
                    songName: { path in
                        PreviewLibrary.songs.first { $0.relativePath == path }?.name ?? path
                    },
                    sectionName: { sections[$0.sectionID ?? ""]?.name ?? "" },
                    sectionStart: { sections[$0.sectionID ?? ""]?.start }),
                chosen: chosen,
                coverArt: { path in
                    PreviewLibrary.songs.first { $0.relativePath == path }?.coverArt
                },
                choose: { _ in })
        }
    }

    #Preview("Choosing a song to chart") {
        ChartSongSheet.preview(
            PreviewLibrary.songs.map { TempoLine(songPath: $0.relativePath, sectionID: nil) },
            chosen: TempoLine(songPath: PreviewLibrary.typicalSong.relativePath, sectionID: nil))
    }

    #Preview("Choosing a song or one of its sections") {
        // The first song, its choruses told apart by where they start; the
        // second without a line of its own, above its solo and bridge
        let first = PreviewLibrary.typicalSong.relativePath
        let second = PreviewLibrary.lessFamiliarSong.relativePath
        ChartSongSheet.preview(
            [
                TempoLine(songPath: first, sectionID: nil),
                TempoLine(songPath: first, sectionID: "chorus"),
                TempoLine(songPath: first, sectionID: "last-chorus"),
                TempoLine(songPath: second, sectionID: "solo"),
                TempoLine(songPath: second, sectionID: "bridge"),
            ],
            chosen: TempoLine(songPath: first, sectionID: "chorus"),
            sections: [
                "chorus": ("Chorus", "1:12"), "last-chorus": ("Chorus", "2:48"),
                "solo": ("Guitar Solo", "2:05"), "bridge": ("Bridge", "2:40"),
            ])
    }
#endif
