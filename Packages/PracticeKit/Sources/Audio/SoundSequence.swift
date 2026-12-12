import Foundation

/// Sounds played one after another, one sequence at a time: a new one,
/// or Stop, ends the one playing, so a sound pressed again, or a card
/// answered, never plays over the last. The task playing is the whole
/// state, so it needs no mode beside it.
@MainActor
public final class SoundSequence {
    /// One sound of a sequence: played `after` the one before it.
    public struct Step {
        /// The wait after the step before; the first's is from the start.
        public let after: Duration
        /// Plays the sound.
        public let play: @MainActor () -> Void

        /// `play`, `after` the step before.
        public init(after: Duration = .zero, play: @escaping @MainActor () -> Void) {
            self.after = after
            self.play = play
        }

        /// A step for each of `items`, `apart`, the first at once, each
        /// played by `play`: a melody's notes, or a progression's chords.
        public static func each<Item: Sendable>(
            of items: [Item], apart: Duration, _ play: @escaping @MainActor (Item) -> Void
        ) -> [Step] {
            items.enumerated().map { index, item in
                Step(after: index == 0 ? .zero : apart) { play(item) }
            }
        }
    }

    private let sleep: @Sendable (Duration) async throws -> Void
    private var playing: Task<Void, Never>?

    /// A sequence that waits with `sleep`: the clock's, or a test's.
    public init(
        sleep: @escaping @Sendable (Duration) async throws -> Void = {
            try await Task.sleep(for: $0)
        }
    ) {
        self.sleep = sleep
    }

    /// Plays `steps` in turn, ending any sequence playing.
    public func play(_ steps: [Step]) {
        stop()
        playing = Task { [sleep] in
            for step in steps {
                do {
                    if step.after > .zero { try await sleep(step.after) }
                } catch {
                    // Stopped while waiting: the rest goes unplayed.
                    return
                }
                guard !Task.isCancelled else { return }
                step.play()
            }
        }
    }

    /// Ends the sequence playing; a sound already started plays out.
    public func stop() {
        playing?.cancel()
        playing = nil
    }

    /// Waits for the sequence playing, if any, to end.
    public func played() async {
        await playing?.value
    }
}
