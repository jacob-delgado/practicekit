import SwiftUI
import Theory

/// Plays a song as part of a setlist: starts it once it loads, moves on
/// when it ends, and shows where the setlist is, above the player.
struct SetlistPlayback: ViewModifier {
    let model: PlayerModel
    @Environment(SetlistRun.self) private var run: SetlistRun?

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                if let run {
                    SetlistBanner(run: run) { run.finish(pausing: model) }
                }
            }
            .onAppear {
                guard let run else { return }
                model.onFinished = { run.songEnded() }
            }
            .onChange(of: run == nil) {
                // Left: the song's end no longer moves a setlist on, and
                // the speed is the practice speed again.
                if run == nil {
                    model.onFinished = nil
                    model.returnToSavedSpeed()
                }
            }
            .onChange(of: model.phase) {
                guard model.phase.isReady, let run, run.takeStart() else { return }
                setUp(for: run)
                // Played directly: Play may still open the next song, as it
                // did a moment ago.
                model.play()
            }
            // The same song twice in a row, or again from the top: it
            // doesn't reopen, so start it here.
            .onChange(of: run?.starts) {
                // Only the view of the song now current: the one being left
                // must not take the next song's start.
                guard let run, run.current?.id == model.song.id else { return }
                if model.phase.isReady, run.takeStart() {
                    setUp(for: run)
                    playFromTheTop()
                }
            }
            .onChange(of: run?.isAwaitingNext, initial: true) {
                // While the next song waits, Play opens it at once; the
                // song now pauses while the guitar is changed for it.
                guard let run, run.isAwaitingNext else {
                    model.playInstead = nil
                    return
                }
                model.pause()
                model.playInstead = { run.playNextNow() }
            }
    }

    /// Sets the song up as the setlist just asked: the chords, notes and
    /// tab follow the guitar in the person's hands.
    private func setUp(for run: SetlistRun) {
        model.yourTuning = run.guitar.tuning
        model.yourCapo = run.guitar.capo
        if run.pace == .full { model.playAtFullSpeedForThisVisit() }
    }

    /// Plays the song again from the top: paused, the jump and Play in
    /// one change; playing, as Next Song leaves it, the jump alone, as
    /// Play would refuse it.
    private func playFromTheTop() {
        if model.isPlaying {
            model.seek(toSeconds: 0)
        } else {
            model.play(fromSeconds: 0)
        }
    }
}

/// "Song 2 of 5 · Friday Night", what's next and what the guitar needs for
/// it, the countdown, and the ways on: the next song now, stop, or at the
/// end play it again or be done.
private struct SetlistBanner: View {
    let run: SetlistRun
    /// Stops the song and leaves the setlist.
    let stop: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "music.note.list").accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                title
                Text(detail).font(.callout)
            }
            Spacer()
            buttons
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.bar)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Setlist")
    }

    /// The count first and whole, the name after it cut short if it must
    /// be: a long name wrapped the count mid-phrase.
    private var title: some View {
        HStack(spacing: 0) {
            Text(place).fixedSize()
            Text(" · \(run.name)").lineLimit(1).truncationMode(.tail)
        }
        .fontWeight(.semibold)
        .help(run.name)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var buttons: some View {
        switch run.phase {
        case .finished:
            Button("Play Again") { run.playAgain() }
            Button("Done", action: stop)
                .keyboardShortcut(.cancelAction)
        case .playing, .countingDown, .waitingToChange, .ended:
            if case .waitingToChange = run.phase {
                Button("Play Next") { run.playNextNow() }
            } else if run.isAwaitingNext {
                Button("Play Next Now") { run.playNextNow() }
            } else if run.next != nil {
                Button("Next Song") { run.playNext() }
            }
            Button("Stop Setlist", action: stop)
                .keyboardShortcut(.cancelAction)
                .help("Stop the song and leave the setlist (Esc)")
        }
    }

    /// "Song 2 of 5", or "All 5 songs played".
    private var place: String {
        run.phase == .finished
            ? "All \(run.songs.count) songs played"
            : "Song \(run.index + 1) of \(run.songs.count)"
    }

    /// What comes next, after "At full speed." when it is.
    private var detail: String {
        run.pace == .full ? "At full speed. \(next)" : next
    }

    private var next: String {
        guard let next = run.next else {
            return run.phase == .finished ? "That was the last song." : "Last song."
        }
        switch run.phase {
        case .countingDown(let left): return "\(next.name) starts in \(left)…"
        case .waitingToChange(let change):
            return "Next: \(next.name). \(change), then press Play Next."
        case .playing, .finished, .ended:
            guard let change = run.changeForNext else { return "Next: \(next.name)" }
            return "Next: \(next.name) (\(change.prefix(1).lowercased() + change.dropFirst()))"
        }
    }
}

#Preview("The first song, a long title next") {
    let run = SetlistRun(
        name: "Friday Night", songs: [PreviewLibrary.typicalSong, PreviewLibrary.longTitleSong]
    ) { _ in }
    return bannerPreview(run)
}

#Preview("Counting down to the next song") {
    let run = SetlistRun(name: "Friday Night", songs: PreviewLibrary.playableSongs) { _ in }
    run.songEnded()
    return bannerPreview(run)
}

#Preview("Waiting for the guitar to be retuned") {
    let run = SetlistRun(
        name: "Friday Night", songs: PreviewLibrary.playableSongs,
        guitars: [GuitarSetup(), GuitarSetup(tuning: .dropD, capo: 1)]
    ) { _ in }
    run.songEnded()
    return bannerPreview(run)
}

#Preview("At full speed, a long setlist name") {
    let run = SetlistRun(
        name: "Songs for the Open Mic at the Village Hall, Second Set",
        songs: PreviewLibrary.playableSongs, pace: .full
    ) { _ in }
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
    SetlistBanner(run: run) {}.frame(width: 700)
}

/// A run through the sample songs, moved on to its last song.
@MainActor
private func onLastSong() -> SetlistRun {
    let run = SetlistRun(name: "Friday Night", songs: PreviewLibrary.playableSongs) { _ in }
    while run.next != nil {
        run.songEnded()
        run.playNextNow()
    }
    return run
}
