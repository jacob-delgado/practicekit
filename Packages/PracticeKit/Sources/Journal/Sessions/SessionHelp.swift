import Foundation
import PracticeVocabulary
import SwiftData

/// A time the coach offered help in a session, and why: "Three misses in
/// a row", "Stuck", "Feeling tense" (docs/design.md, *Coach per step*).
/// With the suggestions taken, it shows which kinds of trouble come up and
/// what was tried for each.
@Model
final class HelpShown {
    /// The identity.
    var id = UUID()
    /// The session it was offered in.
    var session: PracticeSession
    /// Why it appeared, as a ``HelpReason`` raw value.
    var reasonValue = HelpReason.missesInARow.rawValue
    /// When it appeared.
    var at = Date.now

    /// Help offered in `session` for `reason` at `date`.
    init(session: PracticeSession, reason: HelpReason, at date: Date) {
        self.session = session
        reasonValue = reason.rawValue
        at = date
    }

    /// Why it appeared.
    var reason: HelpReason? { HelpReason(rawValue: reasonValue) }
}

/// A suggestion from the coach the person took in a session: "Slow down
/// 8 BPM."
@Model
final class HelpTaken {
    /// The identity.
    var id = UUID()
    /// The session it was taken in.
    var session: PracticeSession
    /// Which suggestion, as a ``CoachSuggestion`` raw value.
    var suggestionValue = CoachSuggestion.hearItFirst.rawValue
    /// How far it slowed the song down, as a share of the song's full
    /// speed: set only for ``CoachSuggestion/slowDownBy``; its BPM is read
    /// against the full speed now, and while the song has none it reads as
    /// the share.
    var slowDownShare: Double?
    /// When it was taken.
    var at = Date.now

    /// `suggestion` taken in `session` at `date`, slowing down by
    /// `slowDownShare` of full speed when it is
    /// ``CoachSuggestion/slowDownBy``.
    init(
        session: PracticeSession, suggestion: CoachSuggestion, slowDownShare: Double?,
        at date: Date
    ) {
        self.session = session
        suggestionValue = suggestion.rawValue
        self.slowDownShare = suggestion == .slowDownBy ? slowDownShare : nil
        at = date
    }

    /// Which suggestion it was.
    var suggestion: CoachSuggestion? { CoachSuggestion(rawValue: suggestionValue) }

    /// What it said, its slow-down in BPM at the song's full speed now:
    /// "Slow down 10%." while the song has no tempo.
    var words: String {
        let slowDown = slowDownShare.map { share in
            session.song?.tempo.bpm(atSpeed: share).map(SlowDown.bpm) ?? .shareOfFullSpeed(share)
        }
        return suggestion?.words(slowingDownBy: slowDown) ?? ""
    }
}

/// One time help appeared: why, and the suggestions taken from it, in
/// words. A report carries it as it is.
public struct HelpEpisode: Codable, Equatable, Sendable {
    /// Why it appeared.
    public let reason: String
    /// The suggestions taken, in order.
    public let taken: [String]

    /// Help for `reason`, with `taken` tried.
    public init(reason: String, taken: [String]) {
        self.reason = reason
        self.taken = taken
    }

    /// "Help: Three misses in a row. Tried: Slow down 10 BPM.", or with
    /// nothing taken, "Help: Stuck. Nothing tried."
    public var line: String {
        let tried = taken.isEmpty ? " Nothing tried." : " Tried: \(taken.joined(separator: " "))"
        return "Help: \(reason).\(tried)"
    }
}

/// A suggestion taken, and when.
public struct TakenHelp: Equatable, Sendable {
    /// The suggestion.
    public let suggestion: CoachSuggestion
    /// When it was taken.
    public let at: Date

    /// `suggestion` taken at `date`.
    public init(suggestion: CoachSuggestion, at date: Date) {
        self.suggestion = suggestion
        at = date
    }
}

extension Journal {
    /// Records that help appeared for `reason` in `session`.
    public func recordHelpShown(
        _ reason: HelpReason, in session: PracticeSession, at date: Date
    ) throws {
        try write { context.insert(HelpShown(session: session, reason: reason, at: date)) }
    }

    /// Records that the person took `suggestion` in `session`, slowing
    /// down by `slowDownShare` of the song's full speed when it is
    /// ``CoachSuggestion/slowDownBy``.
    public func recordHelpTaken(
        _ suggestion: CoachSuggestion, slowDownShare: Double? = nil, in session: PracticeSession,
        at date: Date
    ) throws {
        try write {
            context.insert(
                HelpTaken(
                    session: session, suggestion: suggestion, slowDownShare: slowDownShare,
                    at: date))
        }
    }

    /// Each time help appeared in `session`, in order, with the suggestions
    /// taken while it was showing (those taken after it and before the
    /// next), in today's words.
    public func help(in session: PracticeSession) throws -> [HelpEpisode] {
        let shown = (session.helpShown ?? []).sorted { $0.at < $1.at }
        let taken = (session.helpTaken ?? []).sorted { $0.at < $1.at }
        return shown.indices.map { index in
            let start = shown[index].at
            let end = index + 1 < shown.count ? shown[index + 1].at : .distantFuture
            return HelpEpisode(
                reason: shown[index].reason?.title ?? "",
                taken: taken.filter { $0.at >= start && $0.at < end }.map(\.words))
        }
    }

    /// The suggestions `person` took in `interval`, oldest first, each with
    /// when: for seeing what changed after one.
    public func helpTaken(for person: Person, in interval: DateInterval) throws -> [TakenHelp] {
        let personID = person.persistentModelID
        let (start, end) = (interval.start, interval.end)
        // The person in the fetch, not after it: a fault of each one's
        // session took half a second on a decade's help.
        return try context.fetch(
            FetchDescriptor<HelpTaken>(
                predicate: #Predicate {
                    $0.session.person.persistentModelID == personID && $0.at >= start
                        && $0.at < end
                },
                sortBy: [SortDescriptor(\.at)])
        )
        .compactMap { taken in taken.suggestion.map { TakenHelp(suggestion: $0, at: taken.at) } }
    }
}
