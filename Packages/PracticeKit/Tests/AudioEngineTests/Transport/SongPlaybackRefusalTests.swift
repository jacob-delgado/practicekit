import AudioEngine
import Testing

/// Every transition of the song's playback that its mode can refuse,
/// tried in every mode: one refused leaves the playback as it was, so
/// the player's model never acts on a change half made.
struct SongPlaybackRefusalTests {
    /// A transition that can be refused, by name.
    struct Transition: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let take: @Sendable (inout SongPlayback) throws -> Void

        init(_ name: String, _ take: @escaping @Sendable (inout SongPlayback) throws -> Void) {
            testDescription = name
            self.take = take
        }

        /// Tries it on `playback`, returning whether it was refused.
        func isRefused(on playback: inout SongPlayback) -> Bool {
            do {
                try take(&playback)
                return false
            } catch {
                return true
            }
        }
    }

    static let everyRefusable = [
        Transition("Play") { _ = try $0.play(after: nil) },
        Transition("Pause") { _ = try $0.pause() },
        Transition("Pause counting in") { _ = try $0.pauseCountingIn() },
        Transition("Stop Recording") { try $0.endTake() },
        Transition("A take's input failed") {
            try $0.takeFailedToStart(playingFrom: .whereItIs, replacing: .off)
        },
        Transition("Arm the run") { try $0.armTheRun() },
        Transition("Microphone allowed") { try $0.microphoneAnswered(allowed: true) },
        Transition("Microphone refused") { try $0.microphoneAnswered(allowed: false) },
        Transition("Disarm the run") { try $0.disarmTheRun() },
        Transition("Start the run") { try $0.startTheRun(answering: .playing(0)) },
        Transition("The run's input failed") { try $0.runFailedToStart() },
        Transition("Run marked") { try $0.runMarked() },
        Transition("End the run") { _ = try $0.endTheRun() },
    ]

    static let everyPlayback: [SongPlayback] = [
        .paused(.off), .paused(.arming), .paused(.armed),
        .playing(.waiting(.off)), .playing(.waiting(.arming)), .playing(.waiting(.armed)),
        .playing(.take(.playing(1))), .playing(.take(.firstAgain(after: 2))),
        .playing(.run(.playing(1))), .playing(.run(.firstAgain(after: 2))),
    ]

    @Test(arguments: everyPlayback, everyRefusable)
    func aRefusedTransitionLeavesThePlaybackAsItWas(
        playback: SongPlayback, transition: Transition
    ) {
        // Arrange
        var changed = playback

        // Act
        let refused = transition.isRefused(on: &changed)

        // Assert: taken, it may change anything; refused, nothing
        #expect(!refused || changed == playback)
    }
}
