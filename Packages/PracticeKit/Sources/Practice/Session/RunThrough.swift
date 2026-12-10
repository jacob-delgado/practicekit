/// A review's run through its song (docs/design.md, *Coach per step*):
/// played once, start to finish, and rated Clean or Miss. A miss then
/// says whether the person kept going to the end or stopped, and where it
/// slipped, among the song's parts; a run over one part slipped there.
/// Only that first run is rated; the runs after it, looping where it
/// slipped, are the step's reps.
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

    /// What the run played.
    public enum Span: Equatable, Sendable {
        /// The whole song, with the parts it has marked.
        case song(parts: [SongFocus.Part])
        /// One part of it, when the step has no time for the whole song.
        case part(SongFocus.Part)
    }

    /// What the run played, as it was marked: what its answers and its
    /// rating say, whatever the player shows by the time they are given.
    public struct Played: Equatable, Sendable {
        /// The song, or one part of it.
        public let span: Span
        /// The song's full speed as the run was marked, which its rating
        /// says the run's tempo against; nil when not known.
        public let fullSpeedBPM: Int?

        /// A run over `span`, the song's full speed `fullSpeedBPM`.
        public init(_ span: Span, atFullSpeed fullSpeedBPM: Int?) {
            self.span = span
            self.fullSpeedBPM = fullSpeedBPM
        }

        /// The part the run played, when it played one.
        public var part: SongFocus.Part? {
            guard case .part(let part) = span else { return nil }
            return part
        }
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
    /// What the run played, once it is marked.
    public private(set) var played: Played?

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

    /// Whether the run stopped over the whole song: what, review after
    /// review, makes a learned song fading. One part stopping says
    /// nothing of the rest.
    public var stoppedOverTheWholeSong: Bool {
        guard case .rated(.stopped, _) = phase, case .song = played?.span else { return false }
        return true
    }

    /// The run, marked `rep`, having played `played`: clean is rated; a
    /// miss asks whether it kept going.
    public mutating func mark(_ rep: Rep, over played: Played) throws(Failure) {
        guard phase == .awaitingRun else { throw isAsking ? .notAsked : .alreadyRated }
        self.played = played
        phase = rep == .clean ? .rated(.clean, slippedIn: nil) : .askingIfItKeptGoing
    }

    /// The missed run ended `miss`, kept going to the end or stopped:
    /// over the whole song, asks where it slipped among its parts, or
    /// with none, rates it; over one part, it slipped there.
    public mutating func answer(_ miss: Miss) throws(Failure) {
        guard phase == .askingIfItKeptGoing, let played else { throw .notAsked }
        switch played.span {
        case .song(let parts) where parts.isEmpty:
            phase = .rated(miss.ending, slippedIn: nil)
        case .song(let parts):
            phase = .askingWhereItSlipped(miss, among: parts)
        case .part(let part):
            phase = .rated(miss.ending, slippedIn: part)
        }
    }

    /// The run slipped in `part`, or nil when the person skips saying:
    /// rated.
    public mutating func slipped(in part: SongFocus.Part?) throws(Failure) {
        guard case .askingWhereItSlipped(let miss, let parts) = phase else { throw .notAsked }
        if let part, !parts.contains(part) { throw .noSuchPart }
        phase = .rated(miss.ending, slippedIn: part)
    }
}
