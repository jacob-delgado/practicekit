import Library
import SwiftUI
import UniformTypeIdentifiers

/// The song's lyrics under the waveform (View › Show Lyrics): the line being
/// sung stands out and stays in view. A song without lyrics offers an .lrc
/// file, or LRCLIB for this song alone, which leaves the person's setting
/// as it is.
struct LyricsPanel: View {
    @Bindable var model: PlayerModel
    @Environment(\.onlineLookups) private var lookups

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Remove in the lines' menu, and VoiceOver's actions on the
            // heading, not a trash can beside them that one stray click
            // empties.
            Text("Lyrics").font(.headline)
                .accessibilityActions {
                    if model.lyrics != nil {
                        Button("Remove Lyrics") { model.removeLyrics() }
                    }
                }
            if let lyrics = model.lyrics {
                LyricsLines(lyrics: lyrics, current: model.lyricsLine)
                    .contextMenu {
                        Button("Remove Lyrics", role: .destructive) { model.removeLyrics() }
                    }
            } else {
                missing
            }
            if let problem = model.lyricsProblem {
                TintedIconLabel.problem(problem)
                    .font(.callout)
            }
        }
        .fileImporter(
            isPresented: $model.isChoosingLyricsFile, allowedContentTypes: Self.lyricsTypes
        ) {
            if case .success(let url) = $0 { model.importLyrics(from: url) }
        }
        // Allowed, the lyrics come on their own, as cover art does: once
        // a visit, and again if lookups are turned on while it shows.
        .task(id: "\(model.song.folder.path)|\(lookups.lyrics)") {
            await model.lookUpMissingLyrics(allowed: lookups.lyrics)
        }
    }

    private var missing: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("No lyrics for this song yet.")
            HStack {
                Button("Import Lyrics File…") { model.isChoosingLyricsFile = true }
                    .help("An .lrc file, whose lines carry their times, or plain text")
                Button("Look Up Lyrics") {
                    Task { await model.lookUpLyrics(using: .practiceKit) }
                }
                .help("Sends the song's title, artist, album and length to lrclib.net")
                .disabled(model.isLookingUpLyrics)
                if model.isLookingUpLyrics {
                    ProgressView().controlSize(.small)
                }
            }
            if !lookups.lyrics {
                Text(
                    "Look Up Lyrics asks lrclib.net, a free lyrics site, for this song only, sending its title, artist, album and length."
                )
                .fixedSize(horizontal: false, vertical: true)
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
                            // Weight and a tinted band mark the line sung:
                            // secondary gray for the rest fails contrast
                            // at body size.
                            .fontWeight(index == current ? .semibold : .regular)
                            .padding(.horizontal, 4)
                            .background(
                                index == current ? Color.accentColor.opacity(0.18) : .clear,
                                in: .rect(cornerRadius: 4)
                            )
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
