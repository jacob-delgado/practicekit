import Journal
import Library
import PracticeVocabulary
import SwiftUI
import Theory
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
                    if model.lyricsLane.lyrics != nil {
                        Button("Remove Lyrics") { model.lyricsLane.remove() }
                    }
                }
            if let lyrics = model.lyricsLane.lyrics {
                LyricsLines(lyrics: lyrics, model: model, chords: chords(over: lyrics))
                    .contextMenu {
                        Button("Remove Lyrics", role: .destructive) { model.lyricsLane.remove() }
                    }
            } else {
                missing
            }
            if let problem = model.lyricsLane.problem {
                TintedIconLabel.problem(problem)
                    .font(.callout)
            }
        }
        .fileImporter(
            isPresented: $model.isChoosingLyricsFile, allowedContentTypes: Self.lyricsTypes
        ) {
            if case .success(let url) = $0 { model.lyricsLane.importLyrics(from: url) }
        }
        // Allowed, the lyrics come on their own, as cover art does: once
        // a visit, and again if lookups are turned on while it shows, or
        // Try Again asks after a read that failed.
        .task(
            id: "\(model.song.folder.path)|\(lookups.lyrics)|\(model.lyricsLane.lookupsAskedFor)"
        ) {
            await model.lookUpMissingLyrics(allowed: lookups.lyrics)
        }
    }

    private var missing: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.lyricsLane.offersUndoRemove {
                Text("Edit › Undo \(LyricsLane.removingName) (⌘Z) brings them back.")
            }
            Text("No lyrics for this song yet.")
            HStack {
                Button("Import Lyrics File…") { model.isChoosingLyricsFile = true }
                    .help("An .lrc file, whose lines carry their times, or plain text")
                Button("Look Up Lyrics") {
                    Task { await model.lookUpLyrics(using: .practiceKit) }
                }
                .help("Sends the song's title, artist, album and length to lrclib.net")
                .disabled(model.lyricsLane.isLookingUp)
                if model.lyricsLane.isLookingUp {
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

    /// Each timed line's chords, as the shapes the person plays: the one
    /// sounding as it starts and each change before the next ("G C"); nil
    /// without timed lines or chords.
    private func chords(over lyrics: SongLyrics) -> [LineChords]? {
        guard lyrics.isTimed, let timeline = model.chordLane.timeline else { return nil }
        let times = lyrics.lines.compactMap(\.time)
        return times.indices.map { index in
            let end = times.indices.contains(index + 1) ? times[index + 1] : .infinity
            let chords = timeline.chords(from: times[index], until: end)
            let names = chords.map(model.shapesKey.name(of:))
            return LineChords(
                written: names.joined(separator: " "),
                spoken: zip(chords, names).map { Spelling.spoken(chord: $0, as: $1) }
                    .joined(separator: ", "))
        }
    }

    private static let lyricsTypes: [UTType] =
        [UTType(filenameExtension: "lrc"), .plainText].compactMap(\.self)
}

/// A lyric line's chords, as written over it ("Am7 D") and as VoiceOver
/// says them ("A minor seven, D major"), which "Am" alone would be read as
/// a word.
private struct LineChords: Equatable {
    let written: String
    let spoken: String
}

/// The lines, with the one being sung in bold and scrolled to the middle,
/// each led by its chords where the song has them, as a chord sheet
/// writes them. Untimed lyrics are plain text to read along.
private struct LyricsLines: View {
    let lyrics: SongLyrics
    /// Read for the line being sung, here alone: as the next line starts,
    /// the lines are drawn again, not the panel, whose chords over every
    /// line would be worked out again with it.
    let model: PlayerModel
    /// Each line's chords; nil for none.
    let chords: [LineChords]?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var current: Int? { model.lyricsLine }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(lyrics.lines.enumerated()), id: \.offset) { index, line in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            if let chords { chordsColumn(chords[index]) }
                            words(line, index: index)
                        }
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
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                    reader.scrollTo(line, anchor: .center)
                }
            }
        }
    }

    private func chordsColumn(_ chords: LineChords) -> some View {
        Text(chords.written)
            .fontWeight(.semibold)
            .lineLimit(1)
            .frame(width: 96, alignment: .leading)
            .accessibilityLabel("Chords: \(chords.spoken)")
            .accessibilityHidden(chords.written.isEmpty)
    }

    private func words(_ line: SongLyrics.Line, index: Int) -> some View {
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
    }
}

#Preview("No lyrics, looking up turned off") {
    LyricsPanel(model: .preview())
        .frame(width: 720)
        .padding()
}

#Preview("Lyrics just removed, Edit › Undo offered") {
    let model = PlayerModel.preview().keepingLyrics(
        SongLyrics(lines: [SongLyrics.Line(time: 0, text: "Down along the harbor road")]))
    // The panel's Undo, as its view shows.
    model.lyricsLane.undo.open(on: UndoManager())
    model.lyricsLane.remove()
    return LyricsPanel(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("Looking lyrics up") {
    let model = PlayerModel.preview()
    model.lyricsLane.isLookingUp = true
    return LyricsPanel(model: model)
        .environment(\.onlineLookups, OnlineLookups(coverArt: false, lyrics: true))
        .frame(width: 720)
        .padding()
}

#Preview("Looking up failed") {
    let model = PlayerModel.preview()
    model.lyricsLane.problem = "LRCLIB couldn't be reached. Check the internet connection."
    return LyricsPanel(model: model)
        .environment(\.onlineLookups, OnlineLookups(coverArt: false, lyrics: true))
        .frame(width: 720)
        .padding()
}

#Preview("Timed lyrics under their chords") {
    let lines = ["Down along the harbor road", "The lanterns swing and the tide rolls in"]
    let model = PlayerModel.preview().keepingChords(PlayerModel.previewChords)
        .keepingLyrics(
            SongLyrics(
                lines: lines.enumerated().map {
                    SongLyrics.Line(time: Double($0.offset) * 6, text: $0.element)
                }))
    return LyricsPanel(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("Timed lyrics, the first line sung") {
    let words = [
        "Down along the harbor road", "The lanterns swing and the tide rolls in", "",
        "I left a light on in the window, every night since the autumn you sailed away",
        "So you could find your way back home", "And every night I hum the tune",
        "We used to sing beside the sea", "Down along the harbor road",
    ]
    let model = PlayerModel.preview().keepingLyrics(
        SongLyrics(
            lines: words.enumerated().map {
                SongLyrics.Line(time: Double($0.offset) * 4, text: $0.element)
            }))
    return LyricsPanel(model: model)
        .frame(width: 720)
        .padding()
}
