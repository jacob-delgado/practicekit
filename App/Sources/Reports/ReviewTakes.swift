import Audio
import Foundation
import Journal
import Observation
import Reports

/// The takes a report under review plays, one at a time, heard and never
/// imported: stopped as the window closes, and as someone else is chosen,
/// since the window stays open and its reply is signed by them.
@MainActor
@Observable
final class ReviewTakes {
    /// The take playing, until it is stopped or plays to its end.
    private(set) var playback = SoundPlayback<UUID>.stopped
    /// The take that didn't play when Play was pressed, and why.
    private(set) var unplayable: (take: UUID, failure: SoundFilePlayer.Failure)?
    @ObservationIgnored private let player = SoundFilePlayer()

    /// Where the take playing is, in seconds.
    var currentTime: TimeInterval { player.currentTime }

    /// Plays `recording`, a take of the report at `url` that `sender`
    /// sent, or stops it if it is playing.
    func toggle(_ recording: PracticeReport.Recording, of url: URL, sentBy sender: String) {
        if playback.sound == recording.id {
            stop()
            return
        }
        unplayable = nil
        #if DEBUG
            // UI tests have no sound device to play to, and a take that
            // plays on until stopped holds still for its test to read; or
            // one that can't be read, if the test asks.
            if UITestLibrary.isActive {
                if UITestReview.takesUnreadable {
                    unplayable = (recording.id, .notRead)
                    UnreadTakeNote.announce(sender: sender)
                } else {
                    playback = .playing(recording.id)
                }
                return
            }
        #endif
        do {
            try player.play(PracticeReport.file(of: recording, in: url)) { [weak self] in
                guard let self else { return }
                playback = playback.ended(recording.id)
            }
            playback = .playing(recording.id)
        } catch {
            playback = .stopped
            unplayable = (recording.id, error)
            switch error {
            case .notRead: UnreadTakeNote.announce(sender: sender)
            case .notStarted: SoundNotStartedNote.announce(pressAgain: "Play")
            }
        }
    }

    /// Stops the take playing, if one is.
    func stop() {
        player.stop()
        playback = .stopped
    }
}

/// A take playing stops as someone else is chosen; the window stays.
extension ReviewTakes: PersonSwitchParticipant {
    func take(_ stage: PersonSwitch.Stage, toward person: Person?) {
        if stage == .stopping { stop() }
    }
}
