import AVFoundation

/// Plays one sound file at a time, as a report's take or an imported
/// song's instrument is heard, and says when it plays to its end: starting
/// another stops the one before.
@MainActor
public final class SoundFilePlayer: NSObject, AVAudioPlayerDelegate {
    private var player: AVAudioPlayer?
    /// What to do when the sound playing plays to its end.
    private var ended: (@MainActor () -> Void)?

    /// Why a sound didn't play.
    public enum Failure: Error {
        /// The file couldn't be read as sound.
        case notRead
        /// The Mac's sound output wouldn't start it.
        case notStarted
    }

    /// A player with nothing playing.
    override public init() {}

    /// Plays the file at `url`, stopping the sound before it; `ended` runs
    /// once it plays to its end, never once stopped.
    public func play(_ url: URL, ended: @escaping @MainActor () -> Void) throws(Failure) {
        stop()
        let player: AVAudioPlayer
        do {
            player = try AVAudioPlayer(contentsOf: url)
        } catch {
            // What can't be read is said by the file it is, not its error.
            throw .notRead
        }
        player.delegate = self
        guard player.play() else { throw .notStarted }
        self.player = player
        self.ended = ended
    }

    /// Stops the sound playing, if any.
    public func stop() {
        player?.stop()
        player = nil
        ended = nil
    }

    /// Where the sound playing is, in seconds; 0 with none.
    public var currentTime: TimeInterval { player?.currentTime ?? 0 }

    /// The sound `player` played to its end, said on the main actor.
    nonisolated public func audioPlayerDidFinishPlaying(
        _ player: AVAudioPlayer, successfully flag: Bool
    ) {
        let finished = ObjectIdentifier(player)
        // The delegate isn't promised the main thread: the end is said there.
        Task { @MainActor in self.finished(finished) }
    }

    /// The player `finished` played to its end: said, if it is still the
    /// one this plays and no sound has started on it since.
    private func finished(_ finished: ObjectIdentifier) {
        guard let player, ObjectIdentifier(player) == finished, !player.isPlaying else { return }
        let ended = self.ended
        self.player = nil
        self.ended = nil
        ended?()
    }
}
