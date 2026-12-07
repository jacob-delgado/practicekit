import SwiftUI

/// Plays a song as part of a setlist: starts it once it loads, moves on
/// when it ends, and shows where the setlist is, above the player.
struct SetlistPlayback: ViewModifier {
    let model: PlayerModel
    @Environment(SetlistRun.self) private var run: SetlistRun?

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                if let run { SetlistBanner(run: run) }
            }
            .onAppear {
                guard let run else { return }
                model.onFinished = { run.songEnded() }
            }
            .onChange(of: model.phase) {
                if model.phase == .ready, run?.takeStart() == true, !model.isPlaying {
                    model.togglePlay()
                }
            }
            // The same song twice in a row: it doesn't reopen, so start it here.
            .onChange(of: run?.index) {
                // Only the view of the song now current: the one being left
                // must not take the next song's start.
                guard run?.current?.id == model.song.id else { return }
                if model.phase == .ready, run?.takeStart() == true {
                    model.seek(toSeconds: 0)
                    if !model.isPlaying { model.togglePlay() }
                }
            }
            .onChange(of: run?.countdown) {
                // While counting down, Play opens the next song at once.
                model.playInstead = run?.countdown == nil ? nil : { run?.skipCountdown() }
            }
    }
}

/// "Setlist Friday: 2 of 5. Next: Song C", the countdown, and Stop.
private struct SetlistBanner: View {
    let run: SetlistRun

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "music.note.list").accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Setlist \(run.name): \(run.index + 1) of \(run.songs.count)")
                    .fontWeight(.semibold)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if run.countdown != nil {
                Button("Play Next Now") { run.skipCountdown() }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.bar)
        .accessibilityElement(children: .contain)
    }

    private var detail: String {
        if run.isFinished { return "That was the last song." }
        guard let next = run.next else { return "Last song." }
        if let left = run.countdown { return "\(next.name) starts in \(left)…" }
        return "Next: \(next.name)"
    }
}

#Preview("The first song, a long title next") {
    let songs = PreviewLibrary.playableSongs
    let run = SetlistRun(
        name: "Friday Night", songs: [songs.first, songs.last].compactMap { $0 }
    ) { _ in }
    return bannerPreview(run)
}

#Preview("Counting down to the next song") {
    let run = SetlistRun(name: "Friday Night", songs: PreviewLibrary.playableSongs) { _ in }
    run.songEnded()
    return bannerPreview(run)
}

#Preview("The last song") {
    bannerPreview(onLastSong())
}

#Preview("Played through") {
    let run = onLastSong()
    run.songEnded()
    return bannerPreview(run)
}

/// The banner over a player as wide as the window's main area.
@MainActor
private func bannerPreview(_ run: SetlistRun) -> some View {
    SetlistBanner(run: run).frame(width: 700)
}

/// A run through the sample songs, moved on to its last song.
@MainActor
private func onLastSong() -> SetlistRun {
    let run = SetlistRun(name: "Friday Night", songs: PreviewLibrary.playableSongs) { _ in }
    while run.next != nil {
        run.songEnded()
        run.skipCountdown()
    }
    return run
}
