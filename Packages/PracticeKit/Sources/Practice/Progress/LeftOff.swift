import Foundation
import PracticeVocabulary

/// Where a song was left off (docs/design.md, *Coach per step*): the tempo a
/// play-through, the click and the cold run start it at, and what kind of
/// tempo it is, which says how to name it.
public struct LeftOff: Equatable, Sendable {
    /// What kind of tempo a song was left off at.
    public enum Source: Equatable, Sendable {
        /// The latest held for clean runs in a row in the recent days.
        case heldLately
        /// The last played at in the recent days, which held none.
        case playedLately
        /// The last held before a break: the song was played on none of
        /// the recent days.
        case heldBeforeABreak
    }

    /// Beats per minute.
    public let bpm: Int
    /// What kind of tempo it is.
    public let source: Source

    /// `bpm`, a tempo of `source`'s kind.
    public init(bpm: Int, source: Source) {
        self.bpm = bpm
        self.source = source
    }

    /// Why a song is set to it, said after its tempo: "where you left
    /// off"; after a break, which makes that untrue, "the last tempo you
    /// held".
    public var why: String {
        switch source {
        case .heldLately, .playedLately: "where you left off"
        case .heldBeforeABreak: "the last tempo you held"
        }
    }

    /// Whether it is a tempo held, which a cold run tests; one only
    /// played isn't.
    public var wasHeld: Bool { source != .playedLately }
}

extension PracticeProgress {
    /// Where a song was left off as of `today` (docs/design.md, *Coach per
    /// step*), from `held`, each day it held a tempo, at any time in that
    /// day, in any order, and `lastPlayed`, the day it was last played and
    /// the tempo then: the latest tempo held in the recent days ending
    /// `today`
    /// (``PracticeVocabulary/PracticeMethod/recentWindow(endingOn:)``);
    /// else the tempo last played at in them; else, after a break, the
    /// last tempo held before it; else none. A tempo held longer ago isn't
    /// where the song is now, and one only tried before a break is never
    /// where to start again. `calendar` counts the days.
    public static func leftOff(
        held: [(day: Date, bpm: Int)], lastPlayed: (day: Date, bpm: Int)?, today: Date,
        calendar: Calendar = .current
    ) -> LeftOff? {
        if let bpm = heldLately(held, today: today, calendar: calendar) {
            return LeftOff(bpm: bpm, source: .heldLately)
        }
        if let lastPlayed,
            !isABreak(sinceLastPlayedOn: lastPlayed.day, today: today, calendar: calendar)
        {
            return LeftOff(bpm: lastPlayed.bpm, source: .playedLately)
        }
        return held.max { $0.day < $1.day }.map { LeftOff(bpm: $0.bpm, source: .heldBeforeABreak) }
    }

    /// The latest of `held`, each day a tempo was held, in the recent days
    /// ending `today`; nil if none was.
    public static func heldLately(
        _ held: [(day: Date, bpm: Int)], today: Date, calendar: Calendar = .current
    ) -> Int? {
        guard let recent = PracticeMethod.recentWindow(endingOn: DayNumber(today, in: calendar))
        else { return nil }
        return held.filter { DayNumber($0.day, in: calendar) >= recent.lowerBound }
            .max { $0.day < $1.day }?.bpm
    }

    /// Whether a song last played on `day`, nil if never, was left a break
    /// ago as of `today`: played on none of the recent days.
    public static func isABreak(
        sinceLastPlayedOn day: Date?, today: Date, calendar: Calendar = .current
    ) -> Bool {
        guard let day else { return true }
        guard let recent = PracticeMethod.recentWindow(endingOn: DayNumber(today, in: calendar))
        else { return false }
        return DayNumber(day, in: calendar) < recent.lowerBound
    }
}
