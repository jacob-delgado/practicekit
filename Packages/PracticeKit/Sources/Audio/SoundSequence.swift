import Foundation

/// Sounds played one after another, one sequence at a time: a new one,
/// or Stop, ends the one playing, so a sound pressed again, or a card
/// answered, never plays over the last. The latest sequence's task,
/// playing or ended, is the whole state, so it needs no mode beside it.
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

    private let now: @Sendable () -> ContinuousClock.Instant
    private let sleep: @Sendable (Duration) async throws -> Void
    /// The latest sequence's task, playing or ended: stopped or played
    /// through, it is kept for ``played()`` to wait on.
    private var latest: Task<Void, Never>?

    /// A sequence that tells the time with `now` and waits with `sleep`:
    /// the clock's, or a test's.
    public init(
        now: @escaping @Sendable () -> ContinuousClock.Instant = { .now },
        sleep: @escaping @Sendable (Duration) async throws -> Void = {
            try await Task.sleep(for: $0)
        }
    ) {
        self.now = now
        self.sleep = sleep
    }

    /// Plays `steps` in turn, ending any sequence playing. Each comes
    /// when it is due from the first, not `after` the last ended: a step
    /// that takes time to make its sound (a pluck, built as it plays)
    /// would otherwise hold every later one back by as much. A step found
    /// due already, the main actor having stalled past its turn, plays at
    /// once, and those after it are due from it: played in one turn, the
    /// tone, which takes only the latest sound handed it between blocks,
    /// would sound only the last.
    public func play(_ steps: [Step]) {
        stop()
        latest = Task { [now, sleep] in
            var due = now()
            for step in steps {
                due += step.after
                let wait = now().duration(to: due)
                do {
                    if wait > .zero { try await sleep(wait) }
                } catch {
                    // Stopped while waiting: the rest goes unplayed.
                    return
                }
                guard !Task.isCancelled else { return }
                if wait < .zero { due = now() }
                step.play()
            }
        }
    }

    /// Ends the sequence playing; a sound already started plays out.
    public func stop() {
        latest?.cancel()
    }

    /// Waits for the sequence playing, or the last, to end, stopped or
    /// played through.
    public func played() async {
        await latest?.value
    }
}
