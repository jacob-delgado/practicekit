import Foundation
import Library
import Observation

/// A setlist being played through: each song opens with its saved mix,
/// speed and key and plays; when it ends the next opens after a short
/// countdown (Play skips it), until the last.
@MainActor
@Observable
final class SetlistRun {
    /// Seconds between one song's end and the next song starting.
    static let pause = 4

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
    private(set) var index = 0
    /// Seconds left before the next song, while counting down.
    private(set) var countdown: Int?
    /// Whether the song now open should start playing as soon as it loads.
    private(set) var startsWhenLoaded = true
    /// Whether the last song has played.
    private(set) var isFinished = false
    /// How many times a song has been started, counting the same song
    /// started again, which doesn't reopen.
    private(set) var starts = 0

    @ObservationIgnored private let open: (Song) -> Void
    @ObservationIgnored private let end: () -> Void
    @ObservationIgnored private var timer: Task<Void, Never>?

    /// A run through `songs` at `pace`, opening each with `open`; `end`
    /// ends it, on Stop Setlist or Done.
    init(
        name: String, songs: [Song], pace: Pace = .saved, end: @escaping () -> Void = {},
        open: @escaping (Song) -> Void
    ) {
        self.name = name
        self.songs = songs
        self.pace = pace
        self.end = end
        self.open = open
    }

    /// The song playing or about to.
    var current: Song? { songs.indices.contains(index) ? songs[index] : nil }
    /// The song after it, if any.
    var next: Song? { songs.indices.contains(index + 1) ? songs[index + 1] : nil }

    /// Opens the first song.
    func start() {
        guard let current else { return }
        open(current)
    }

    /// The song now open loaded: whether to start it, once.
    func takeStart() -> Bool {
        defer { startsWhenLoaded = false }
        return startsWhenLoaded
    }

    /// The current song played to its end: count down to the next, or
    /// finish after the last.
    func songEnded() {
        guard next != nil else {
            isFinished = true
            return
        }
        countdown = Self.pause
        timer?.cancel()
        timer = Task { [weak self] in
            while let left = self?.countdown, left > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                self?.countdown = left - 1
            }
            guard !Task.isCancelled else { return }
            self?.advance()
        }
    }

    /// Opens the next song now, without waiting out the countdown.
    func skipCountdown() {
        guard countdown != nil else { return }
        timer?.cancel()
        advance()
    }

    /// Moves on to the next song now, mid-song or counting down.
    func playNext() {
        guard next != nil else { return }
        timer?.cancel()
        advance()
    }

    /// Plays the setlist through again from its first song.
    func playAgain() {
        timer?.cancel()
        countdown = nil
        isFinished = false
        index = 0
        begin()
    }

    private func advance() {
        countdown = nil
        index += 1
        begin()
    }

    private func begin() {
        startsWhenLoaded = true
        starts += 1
        if let current { open(current) }
    }

    /// Stops the run where it is.
    func stop() {
        timer?.cancel()
        countdown = nil
    }

    /// Pauses `player` and leaves the run: Stop Setlist, or Done after
    /// the last song.
    func finish(pausing player: PlayerModel?) {
        if let player, player.isPlaying { player.togglePlay() }
        stop()
        end()
    }
}
