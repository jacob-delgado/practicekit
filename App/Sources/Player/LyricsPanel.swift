import Library
import SwiftUI
import UniformTypeIdentifiers

/// The song's lyrics under the waveform (View › Show Lyrics): the line being
/// sung stands out and stays in view. A song without lyrics offers an .lrc
/// file, or LRCLIB when the person has allowed looking lyrics up.
struct LyricsPanel: View {
    @Bindable var model: PlayerModel
    @Environment(\.onlineLookups) private var lookups
    @State private var isImporting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Lyrics").font(.headline)
                Spacer()
                if model.lyrics != nil {
                    Button("Remove Lyrics", systemImage: "trash") { model.removeLyrics() }
                        .buttonStyle(.borderless)
                }
            }
            if let lyrics = model.lyrics {
                LyricsLines(lyrics: lyrics, current: model.lyricsLine)
            } else {
                missing
            }
            if let problem = model.lyricsProblem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: Self.lyricsTypes) {
            if case .success(let url) = $0 { model.importLyrics(from: url) }
        }
    }

    private var missing: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("No lyrics for this song yet.").foregroundStyle(.secondary)
            HStack {
                Button("Import Lyrics File…") { isImporting = true }
                    .help("An .lrc file, whose lines carry their times, or plain text")
                if lookups.lyrics {
                    Button("Look Up in LRCLIB") {
                        Task { await model.lookUpLyrics(using: .practiceKit) }
                    }
                    .help("Sends the song's title, artist, album and length to lrclib.net")
                    .disabled(model.isLookingUpLyrics)
                    if model.isLookingUpLyrics {
                        ProgressView().controlSize(.small)
                    }
                }
            }
            if !lookups.lyrics {
                Text("To look lyrics up online, turn on Look up lyrics in Settings › People.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private static let lyricsTypes: [UTType] =
        [UTType(filenameExtension: "lrc"), .plainText].compactMap(\.self)
}

/// The lines, with the one being sung in bold and scrolled to the middle.
/// Untimed lyrics are plain text to read along.
private struct LyricsLines: View {
    let lyrics: SongLyrics
    let current: Int?

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(lyrics.lines.enumerated()), id: \.offset) { index, line in
                        Text(line.text.isEmpty ? " " : line.text)
                            .fontWeight(index == current ? .semibold : .regular)
                            .foregroundStyle(index == current ? .primary : .secondary)
                            .accessibilityAddTraits(index == current ? .isSelected : [])
                            .id(index)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }
            .frame(height: 140)
            .accessibilityLabel("Lyrics")
            .onChange(of: current) { _, line in
                guard let line else { return }
                withAnimation(.easeInOut(duration: 0.25)) { reader.scrollTo(line, anchor: .center) }
            }
        }
    }
}
