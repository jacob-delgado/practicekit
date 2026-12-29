import Journal
import Library
import PracticeVocabulary
import SwiftUI

/// Today's song to work on: the one chosen, or a way to choose one; with
/// none that can play, Import Songs… instead of a row that can't be chosen.
struct SongToWorkOn: View {
    let model: TodayModel
    let songs: [Song]
    /// Opens the song picker.
    let choose: () -> Void
    let importSongs: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if songs.contains(where: \.isPlayable) { chooser } else { importer }
            // A section's rise is progress the song's flat line hides,
            // and the next step is the whole song a little faster.
            if let ahead = model.sectionAhead(songs: songs) {
                Text(
                    "\(ahead.name) is up to \(ahead.bpm) BPM; try the whole song at \(ahead.tryWholeSongAt)."
                )
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The card: choosing the song, and inside it, removing the one chosen,
    /// so the card spans the page as the drill rows below it do. The
    /// chevron ends the card, as on a row that opens something, with
    /// Remove Song before it; the whole card but Remove Song chooses, up to
    /// its edges.
    private var chooser: some View {
        HStack(spacing: 12) {
            Button(action: choose) {
                HStack(spacing: 16) {
                    CoverArtView(
                        cover: chosenSong?.coverArt, fallbackSymbol: "music.note", size: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Song to work on today").font(.headline)
                        Text(chosenSong?.name ?? "Choose a song (optional)")
                        // On a line of its own: after a long title, ", Chorus"
                        // was missed, and the plan read as the whole song's.
                        if let part = model.focus.song?.part, chosenSong != nil {
                            Text("Part: \(part.name)").fontWeight(.semibold)
                        }
                    }
                    Spacer()
                }
                .padding([.leading, .vertical], 12)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Song to work on today: \(chosenName ?? "none chosen")")
            if model.songID != nil {
                Button("Remove Song", systemImage: "xmark.circle") { model.clearSong() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Work on drills only")
            }
            // The card's button chooses for VoiceOver; the chevron is only
            // more of it to click.
            Image(systemName: "chevron.right")
                .padding([.trailing, .vertical], 12)
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
                .onTapGesture(perform: choose)
                .accessibilityHidden(true)
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
    }

    private var importer: some View {
        HStack(spacing: 16) {
            CoverArtView(cover: nil, fallbackSymbol: "music.note", size: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text("Song to work on today").font(.headline)
                Text(
                    songs.isEmpty
                        ? "Import a song to practice with it. The drills below don't need one."
                        : "No song can play yet: import one, or open a song in the sidebar and import it again."
                )
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Import Songs…", action: importSongs)
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Song to work on today")
    }

    private var chosenSong: Song? { songs.first { $0.id == model.songID } }

    /// "Song A" or "Song A, Chorus".
    private var chosenName: String? {
        guard let name = chosenSong?.name else { return nil }
        return model.focus.song?.part.map { "\(name), \($0.name)" } ?? name
    }
}

#Preview("None chosen") {
    songToWorkOnPreview(TodayModel.preview(PreviewLibrary.empty()), songs: PreviewLibrary.songs)
}

#Preview("A section chosen") {
    let model = TodayModel.preview(PreviewLibrary.empty())
    model.chooseSong(
        PreviewLibrary.longTitleSong.id,
        part: SongSection(name: "Chorus", start: 41, end: 63))
    return songToWorkOnPreview(model, songs: PreviewLibrary.songs)
}

#Preview("No songs yet") {
    songToWorkOnPreview(TodayModel.preview(PreviewLibrary.empty()), songs: [])
}

#Preview("Songs, but none can play") {
    songToWorkOnPreview(
        TodayModel.preview(PreviewLibrary.empty()), songs: [PreviewLibrary.stemsDeletedSong])
}

/// The song row on `model`, as wide as Today's column.
@MainActor
private func songToWorkOnPreview(_ model: TodayModel, songs: [Song]) -> some View {
    SongToWorkOn(model: model, songs: songs, choose: {}, importSongs: {})
        .frame(width: 592)
        .padding()
}
