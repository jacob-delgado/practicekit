/// What is derived of a person's practice: day summaries, review facts
/// and quiz standings, kept current by each write, and rebuilt whole
/// when this build's folds differ from those they were built with
/// (``Journal/derivedFactsFingerprint``).
public enum DerivedFacts {
    /// How far a rebuild has come: the parts of a person's history it
    /// has folded afresh (their ended sessions, the songs they placed and
    /// their ended quiz days) of all it has to.
    public struct Progress: Equatable, Sendable {
        /// The parts folded afresh so far.
        public let done: Int
        /// Every part it folds, as far as it knew when it began.
        public let total: Int

        /// `done` parts of `total`.
        public init(done: Int, of total: Int) {
            self.done = done
            self.total = total
        }

        /// How much of it is done, from 0 to 1.
        public var fraction: Double {
            total > 0 ? min(Double(done) / Double(total), 1) : 0
        }
    }

    /// A rebuild that hasn't ended, as its holder keeps it while the
    /// person's derived reads wait: under way, or failed until Try Again.
    /// A rebuild cancelled is in neither; it starts again from the
    /// beginning when its person is chosen again.
    public enum State: Equatable, Sendable {
        /// Under way, this far.
        case rebuilding(Progress)
        /// Failed: nothing derived of the person reads until a rebuild
        /// begun again ends.
        case failed
    }
}
