import Library
import SwiftUI
import UniformTypeIdentifiers

/// The song's lyrics under the waveform (View › Show Lyrics): the line being
/// sung stands out and stays in view. A song without lyrics offers an .lrc
/// file, or LRCLIB, which turns looking lyrics up on when it is off.
struct LyricsPanel: View {
    @Bindable var model: PlayerModel
    @Environment(\.onlineLookups) private var lookups
    @Environment(\.setOnlineLookups) private var setLookups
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
                TintedIconLabel.problem(problem)
                    .font(.callout)
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: Self.lyricsTypes) {
            if case .success(let url) = $0 { model.importLyrics(from: url) }
        }
    }

    private var missing: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("No lyrics for this song yet.")
            HStack {
                Button("Import Lyrics File…") { isImporting = true }
                    .help("An .lrc file, whose lines carry their times, or plain text")
                Button("Look Up Lyrics", action: lookUp)
                    .help("Sends the song's title, artist, album and length to lrclib.net")
                    .disabled(model.isLookingUpLyrics)
                if model.isLookingUpLyrics {
                    ProgressView().controlSize(.small)
                }
            }
            if !lookups.lyrics {
                Text(
                    "Look Up Lyrics asks LRCLIB (lrclib.net), sending the song's title, artist, album and length, and turns on looking lyrics up for your songs. You can turn it off in Settings › General."
                )
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Looks the lyrics up, first turning looking them up on if it is off:
    /// pressing the button is the person's yes.
    private func lookUp() {
        if !lookups.lyrics {
            var choice = lookups
            choice.lyrics = true
            setLookups(choice)
        }
        Task { await model.lookUpLyrics(using: .practiceKit) }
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

#Preview("No lyrics, looking up turned off") {
    LyricsPanel(model: .preview())
        .frame(width: 720)
        .padding()
}

#Preview("Looking lyrics up") {
    let model = PlayerModel.preview()
    model.isLookingUpLyrics = true
    return LyricsPanel(model: model)
        .environment(\.onlineLookups, OnlineChoice(coverArt: false, lyrics: true))
        .frame(width: 720)
        .padding()
}

#Preview("Looking up failed") {
    let model = PlayerModel.preview()
    model.lyricsProblem = "LRCLIB couldn't be reached. Check the internet connection."
    return LyricsPanel(model: model)
        .environment(\.onlineLookups, OnlineChoice(coverArt: false, lyrics: true))
        .frame(width: 720)
        .padding()
}

#Preview("Timed lyrics, the first line sung") {
    let model = PlayerModel.preview()
    let words = [
        "Down along the harbor road", "The lanterns swing and the tide rolls in", "",
        "I left a light on in the window, every night since the autumn you sailed away",
        "So you could find your way back home", "And every night I hum the tune",
        "We used to sing beside the sea", "Down along the harbor road",
    ]
    model.lyrics = SongLyrics(
        lines: words.enumerated().map {
            SongLyrics.Line(time: Double($0.offset) * 4, text: $0.element)
        }
    )
    return LyricsPanel(model: model)
        .frame(width: 720)
        .padding()
}
