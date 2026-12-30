import Coaching
import Practice
import PracticeVocabulary
import Theory

/// A player in a session's previews, which loads no song: it shows the
/// sample song with `songParts` marked, and has played nothing.
@MainActor
final class PreviewStepPlayer: StepPlayer {
    /// One with no parts marked.
    static let plain = PreviewStepPlayer()

    let songID = PreviewLibrary.typicalSong.id
    let songParts: [SongFocus.Part]
    /// Its parts, as the song's sections: no suggestions.
    var songSections: SongSections {
        SongSections(
            songParts.map {
                SongSection(
                    id: $0.id, name: $0.name, start: $0.seconds.lowerBound,
                    end: $0.seconds.upperBound)
            })
    }
    /// How it plays the song, as a preview last said.
    var playing = HowPlayed()

    /// The sample song with `parts` marked, numbered as a player numbers
    /// them.
    init(parts: [SongFocus.Part] = []) {
        songParts = SongFocus.Part.numbered(parts)
    }

    func takePlayed() -> PlayedSinceLastRun? { nil }
    func forgetPlayed() {}
    /// It plays nothing, so counts nothing in.
    let isCountingIn = false
    func loop(_ part: SongFocus.Part?) {}
    func partLoop(over part: SongFocus.Part) -> PartLoop {
        PartLoop(over: part, barSeconds: 2, songSeconds: nil)
    }
    func setUpForTheTest(looping part: SongFocus.Part?) {}
    func hold(
        _ setUp: TestSetUp, movedBefore before: KeyMove?,
        changed: @escaping (TestSetUp) -> Void
    ) -> KeyMove? { nil }
    func dropTheTestSetUp() -> ModalScale? { nil }
    func runMarked() {}
    func endTheRun() {}
}

extension SessionModel {
    /// The step's song shown by `player`, which loads none, as `playing`:
    /// as the window tells the session of its own player.
    func previewShows(_ playing: HowPlayed, by player: PreviewStepPlayer = .plain) {
        player.playing = playing
        playerShows(player)
    }
}
