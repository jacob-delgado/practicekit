import AudioEngine
import Testing

/// Every transition of the song's playback that its mode can refuse,
/// tried in every mode: which modes refuse it, and why, is pinned, and
/// one refused leaves the playback as it was, so the player's model never
/// acts on a change half made.
struct SongPlaybackRefusalTests {
    typealias Refusal = SongPlayback.Refusal

    /// A transition that can be refused, by name, with what each mode
    /// answers: nil where it is taken, its refusal where it isn't.
    struct Transition: Sendable, CustomTestStringConvertible {
        let testDescription: String
        /// What each of ``everyPlayback`` answers, in its order.
        let answers: [Refusal?]
        let take: @Sendable (inout SongPlayback) throws(Refusal) -> Void

        /// `name`, answered as `paused` says by the song paused with no
        /// run's take, one arming and one armed; as `waiting` says by the
        /// song playing with the same; and as `take` and `run` say by a
        /// take, and the run's, on its first pass and after the loop.
        init(
            _ name: String, paused: [Refusal?], waiting: [Refusal?], take: [Refusal?],
            run: [Refusal?],
            _ transition: @escaping @Sendable (inout SongPlayback) throws(Refusal) -> Void
        ) {
            testDescription = name
            answers = paused + waiting + take + run
            self.take = transition
        }

        /// Tries it on `playback`, returning its refusal, or nil once taken.
        func refusal(on playback: inout SongPlayback) -> Refusal? {
            do {
                try take(&playback)
                return nil
            } catch {
                return error
            }
        }
    }

    static let everyPlayback: [SongPlayback] = [
        .paused(.off), .paused(.arming), .paused(.armed),
        .playing(.waiting(.off)), .playing(.waiting(.arming)), .playing(.waiting(.armed)),
        .playing(.take(.playing(1))), .playing(.take(.firstAgain(after: 2))),
        .playing(.run(.playing(1))), .playing(.run(.firstAgain(after: 2))),
    ]

    static let everyRefusable = [
        Transition(
            "Play", paused: [nil, nil, nil],
            waiting: [.alreadyPlaying, .alreadyPlaying, .alreadyPlaying],
            take: [.alreadyPlaying, .alreadyPlaying], run: [.alreadyPlaying, .alreadyPlaying]
        ) { playback throws(Refusal) in _ = try playback.play(after: nil) },
        Transition(
            "Pause", paused: [.alreadyPaused, .alreadyPaused, .alreadyPaused],
            waiting: [nil, nil, nil], take: [nil, nil], run: [nil, nil]
        ) { playback throws(Refusal) in _ = try playback.pause() },
        Transition(
            "Pause counting in", paused: [.alreadyPaused, .alreadyPaused, .alreadyPaused],
            waiting: [nil, nil, nil], take: [nil, nil], run: [nil, nil]
        ) { playback throws(Refusal) in _ = try playback.pauseCountingIn() },
        Transition(
            "Stop Recording", paused: [.notRecording, .notRecording, .notRecording],
            waiting: [.notRecording, .notRecording, .notRecording], take: [nil, nil],
            run: [nil, nil]
        ) { playback throws(Refusal) in try playback.endTake() },
        Transition(
            "A take's input failed", paused: [.notRecording, .notRecording, .notRecording],
            waiting: [.notRecording, .notRecording, .notRecording], take: [nil, nil],
            run: [.notRecording, .notRecording]
        ) { playback throws(Refusal) in
            try playback.takeFailedToStart(playingFrom: .whereItIs, replacing: .off)
        },
        Transition(
            "Arm the run", paused: [nil, .runArmed, .runArmed],
            waiting: [nil, .runArmed, .runArmed], take: [.recording, .recording],
            run: [.recording, .recording]
        ) { playback throws(Refusal) in try playback.armTheRun() },
        Transition(
            "Microphone allowed", paused: [.notArming, nil, .notArming],
            waiting: [.notArming, nil, .notArming], take: [.notArming, .notArming],
            run: [.notArming, .notArming]
        ) { playback throws(Refusal) in try playback.microphoneAnswered(allowed: true) },
        Transition(
            "Microphone refused", paused: [.notArming, nil, .notArming],
            waiting: [.notArming, nil, .notArming], take: [.notArming, .notArming],
            run: [.notArming, .notArming]
        ) { playback throws(Refusal) in try playback.microphoneAnswered(allowed: false) },
        Transition(
            "Disarm the run", paused: [.runNotArmed, nil, nil], waiting: [.runNotArmed, nil, nil],
            take: [.runNotArmed, .runNotArmed], run: [.runNotArmed, .runNotArmed]
        ) { playback throws(Refusal) in try playback.disarmTheRun() },
        Transition(
            "Start the run", paused: [.runNotArmed, .runNotArmed, nil],
            waiting: [.runNotArmed, .runNotArmed, nil], take: [.runNotArmed, .runNotArmed],
            run: [.runNotArmed, .runNotArmed]
        ) { playback throws(Refusal) in try playback.startTheRun(answering: .playing(0)) },
        Transition(
            "The run's input failed", paused: [.notRecording, .notRecording, .notRecording],
            waiting: [.notRecording, .notRecording, .notRecording],
            take: [.notRecording, .notRecording], run: [nil, nil]
        ) { playback throws(Refusal) in try playback.runFailedToStart() },
        Transition(
            "Run marked", paused: [.notTheRun, .notTheRun, .notTheRun],
            waiting: [.notTheRun, .notTheRun, .notTheRun], take: [.notTheRun, .notTheRun],
            run: [nil, nil]
        ) { playback throws(Refusal) in try playback.runMarked() },
        Transition(
            "End the run", paused: [.notTheRun, nil, nil], waiting: [.notTheRun, nil, nil],
            take: [.notTheRun, .notTheRun], run: [nil, nil]
        ) { playback throws(Refusal) in _ = try playback.endTheRun() },
    ]

    /// Each mode with a transition the table says it refuses.
    static let everyRefused = everyRefusable.flatMap { transition in
        zip(everyPlayback, transition.answers).compactMap { playback, answer in
            answer == nil ? nil : (playback, transition)
        }
    }

    @Test(arguments: everyRefusable)
    func eachModeAnswersATransitionAsTheTableSays(transition: Transition) {
        // Arrange
        var playbacks = Self.everyPlayback

        // Act
        let answers = playbacks.indices.map { transition.refusal(on: &playbacks[$0]) }

        // Assert
        #expect(answers == transition.answers)
    }

    @Test(arguments: everyRefused)
    func aRefusedTransitionLeavesThePlaybackAsItWas(
        playback: SongPlayback, transition: Transition
    ) {
        // Arrange
        var changed = playback

        // Act
        let refusal = transition.refusal(on: &changed)

        // Assert
        #expect(refusal != nil)
        #expect(changed == playback)
    }
}
