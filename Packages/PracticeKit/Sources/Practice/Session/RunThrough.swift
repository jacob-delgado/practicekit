/// A review's run through its song (docs/design.md, *Coach per step*):
/// played once, start to finish, and rated Clean or Miss. A miss then
/// says whether the person kept going to the end or stopped, and where it
/// slipped, among the song's parts. Only that first run is rated; the
/// runs after it, looping where it slipped, are the step's reps.
public struct RunThrough: Equatable, Sendable {
    /// How the run went.
    public enum Ending: Equatable, Sendable {
        /// Clean, start to finish.
        case clean
        /// Not clean, but the person kept going to the end.
        case keptGoing
        /// The person stopped, or lost their place and sat out.
        case stopped
    }

    /// How a missed run ended.
    public enum Miss: Equatable, Sendable {
        /// The person kept going to the end.
        case keptGoing
        /// The person stopped, or lost their place and sat out.
        case stopped

        /// The run's ending.
        public var ending: Ending { self == .keptGoing ? .keptGoing : .stopped }
    }

    /// Where the rating is.
    public enum Phase: Equatable, Sendable {
        /// The run is still to be played.
        case awaitingRun
        /// The run missed: did it keep going to the end?
        case askingIfItKeptGoing
        /// It missed, ended so: where, of `among`, did it slip?
        case askingWhereItSlipped(Miss, among: [SongFocus.Part])
        /// Rated: how it ended, and the part it slipped in when said.
        case rated(Ending, slippedIn: SongFocus.Part?)
    }

    /// Why a rating couldn't be given.
    public enum Failure: Error, Equatable {
        /// The run is rated already: later runs are reps.
        case alreadyRated
        /// The rating isn't asking that now.
        case notAsked
        /// The part isn't one the song has.
        case noSuchPart
    }

    /// Where the rating is.
    public private(set) var phase = Phase.awaitingRun

    /// A run through still to be played.
    public init() {}

    /// Whether it is asking a question about the run: until answered,
    /// Clean and Miss answer it instead of marking a run.
    public var isAsking: Bool {
        switch phase {
        case .askingIfItKeptGoing, .askingWhereItSlipped: true
        case .awaitingRun, .rated: false
        }
    }

    /// How it ended, once that is known.
    public var ending: Ending? {
        switch phase {
        case .awaitingRun, .askingIfItKeptGoing: nil
        case .askingWhereItSlipped(let miss, _): miss.ending
        case .rated(let ending, _): ending
        }
    }

    /// The run, marked `rep`: clean is rated; a miss asks whether it kept
    /// going.
    public mutating func mark(_ rep: Rep) throws(Failure) {
        guard phase == .awaitingRun else { throw isAsking ? .notAsked : .alreadyRated }
        phase = rep == .clean ? .rated(.clean, slippedIn: nil) : .askingIfItKeptGoing
    }

    /// The missed run ended `miss`, kept going to the end or stopped:
    /// asks where it slipped among `parts`; with none, or one, there is
    /// nothing to ask, and it is rated, slipped in the one.
    public mutating func answer(_ miss: Miss, parts: [SongFocus.Part]) throws(Failure) {
        guard phase == .askingIfItKeptGoing else { throw .notAsked }
        phase =
            parts.count > 1
            ? .askingWhereItSlipped(miss, among: parts)
            : .rated(miss.ending, slippedIn: parts.first)
    }

    /// The run slipped in `part`, or nil when the person skips saying:
    /// rated.
    public mutating func slipped(in part: SongFocus.Part?) throws(Failure) {
        guard case .askingWhereItSlipped(let miss, let parts) = phase else { throw .notAsked }
        if let part, !parts.contains(part) { throw .noSuchPart }
        phase = .rated(miss.ending, slippedIn: part)
    }
}
