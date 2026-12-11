import Foundation
import Library
import Observation
import Practice
import Theory

/// A setlist being played through: each song opens with its saved mix,
/// speed and key and plays; when it ends the next opens after a short
/// countdown (Play skips it), or, when the guitar must be retuned or its
/// capo moved for it, once the person presses Play; until the last.
/// `SetlistPlaythrough` decides where the run goes; this opens the songs
/// and keeps the countdown's time.
@MainActor
@Observable
final class SetlistRun {
    typealias Phase = SetlistPlaythrough.Phase

    /// How fast the songs play.
    enum Pace {
        /// Each at the speed saved for it.
        case saved
        /// Each at full speed, as at a gig, the saved speeds kept.
        case full
    }

    let name: String
    /// The songs to play, in order; songs no longer in the library are left out.
    let songs: [Song]
    let pace: Pace
    private(set) var playthrough: SetlistPlaythrough
    /// Whether the song now open should start playing as soon as it loads.
    private(set) var startsWhenLoaded = true

    @ObservationIgnored private let open: (Song) -> Void
    @ObservationIgnored private let end: () -> Void
    @ObservationIgnored private var timer: Task<Void, Never>?

    /// A run through `songs` at `pace`, opening each with `open`;
    /// `guitars` are the guitars they ask for, nil where not known, and
    /// `end` ends the run, on Stop Setlist or Done.
    init(
        name: String, songs: [Song], pace: Pace = .saved, guitars: [GuitarSetup?] = [],
        end: @escaping () -> Void = {}, open: @escaping (Song) -> Void
    ) {
        self.name = name
        self.songs = songs
        self.pace = pace
        playthrough = SetlistPlaythrough(
            guitars: songs.indices.map { guitars.indices.contains($0) ? guitars[$0] : nil })
        self.end = end
        self.open = open
    }

    var phase: Phase { playthrough.phase }
    var index: Int { playthrough.index }
    /// How many times a song has been started, counting the same song
    /// started again, which doesn't reopen.
    var starts: Int { playthrough.starts }
    /// The song playing or about to.
    var current: Song? { songs.indices.contains(index) ? songs[index] : nil }
    /// The song after it, or the first again, if any.
    var next: Song? { playthrough.next.map { songs[$0] } }
    /// What the guitar needs changed for the next song, if anything.
    var changeForNext: String? { playthrough.changeForNext }
    /// The guitar the song on asks for.
    var guitar: GuitarSetup { playthrough.guitar }
    /// Whether the next song waits to start: Play starts it.
    var isAwaitingNext: Bool { playthrough.isAwaitingNext }

    /// Opens the first song, which waits for Play if the guitar must be
    /// changed for it.
    func start() {
        guard let current else { return }
        startsWhenLoaded = !isAwaitingNext
        open(current)
    }

    /// The song now open loaded: whether to start it, once.
    func takeStart() -> Bool {
        defer { startsWhenLoaded = false }
        return startsWhenLoaded
    }

    /// The current song played to its end: finish after the last, wait for
    /// a guitar change the next needs, or count down to it.
    func songEnded() { move { $0.songEnded() } }

    /// Opens the next song now, counting down or waiting for the guitar.
    func playNextNow() { move { $0.playNextNow() } }

    /// Moves on mid-song: to the next song, or to wait for a change it
    /// needs.
    func playNext() { move { $0.playNext() } }

    /// Plays the setlist through again from its first song.
    func playAgain() { move { $0.playAgain() } }

    /// Stops the run where it is, for good.
    func stop() { move { $0.stop() } }

    /// Pauses `player` and leaves the run: Stop Setlist, or Done after
    /// the last song.
    func finish(pausing player: PlayerModel?) {
        player?.pause()
        stop()
        end()
    }

    /// Moves the run on, then opens the song it started, if it did, and
    /// keeps the countdown's time while it counts.
    private func move(_ transition: (inout SetlistPlaythrough) -> Void) {
        let started = playthrough.starts
        transition(&playthrough)
        if playthrough.starts != started { begin() }
        if case .countingDown = phase {
            if timer == nil { countDown() }
        } else {
            timer?.cancel()
            timer = nil
        }
    }

    private func begin() {
        startsWhenLoaded = true
        if let current { open(current) }
    }

    private func countDown() {
        timer = Task { [weak self] in
            while true {
                do {
                    try await Task.sleep(for: .seconds(1))
                } catch {
                    return  // cancelled: moved on or stopped
                }
                // A sleep that ended just before the run moved on still
                // returns; then the task is cancelled, and its tick
                // mustn't move the run a second time.
                guard !Task.isCancelled, let self, case .countingDown = self.phase else { return }
                self.move { $0.tick() }
            }
        }
    }
}
