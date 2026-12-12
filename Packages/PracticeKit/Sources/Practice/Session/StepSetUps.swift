/// Which set-ups each of a session's steps has had, as a player first
/// showed its song: the song set to where it was left off (a cold run's,
/// or a play-through's of another song), and the cold run set up to
/// count. It holds only that each was done, never the tempo: the app
/// works that out (`SessionModel.leftOffBPM`) and its window sets it
/// (`LoadsTheLeftOffTempo`). Each is done once a step, so what the person
/// changes after it stays: on coming back to the song from another
/// screen, and on coming back to the step from another.
public struct StepSetUps: Equatable, Sendable {
    /// A set-up a step has once.
    private enum SetUp: Hashable, Sendable {
        /// The song set to where it was left off.
        case leftOffTempo
        /// The song set up for a cold run that can count.
        case coldRun
    }

    private struct Done: Hashable, Sendable {
        let step: Int
        let setUp: SetUp
    }

    private var done: Set<Done> = []

    /// None done yet, as a session starts.
    public init() {}

    /// Takes `bpm`, the tempo `step` asks for (or none), to set the song
    /// to as a player shows it with its tempo known: the tempo the first
    /// time one is asked for on the step; nil after that, and while none
    /// is.
    public mutating func takeLeftOffTempo(_ bpm: Int?, onStep step: Int) -> Int? {
        guard let bpm, done.insert(Done(step: step, setUp: .leftOffTempo)).inserted else {
            return nil
        }
        return bpm
    }

    /// Takes the cold run's set-up on `step`: true the first time, for the
    /// player to set it up; false after.
    public mutating func takeColdRun(onStep step: Int) -> Bool {
        done.insert(Done(step: step, setUp: .coldRun)).inserted
    }
}
