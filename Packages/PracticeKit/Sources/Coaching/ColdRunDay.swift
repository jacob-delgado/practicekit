import Foundation
import Journal
import PracticeVocabulary

/// Today's cold run of a song held at full speed, as one of the days that
/// pass it (``FullSpeedStage``): which day it can be, and what the coach
/// says of it.
public struct ColdRunDay: Equatable, Sendable {
    /// The days the method asks for.
    public let needed: Int
    /// The days already counted, oldest first.
    public let counted: [Date]
    /// Whether no cold run has tried the song alone since it held full
    /// speed, so today's is its first that can count.
    public let isFirst: Bool

    /// Which day today can be: the one after those counted.
    public var number: Int { counted.count + 1 }

    /// Today's cold run of a song at `fullSpeedBPM`, from each day's held
    /// tempo and its cold runs, ever, with `needed` days passing it; nil
    /// while it hasn't held full speed, or once enough days passed it.
    public init?(held: [DayTempo], coldRuns: [ColdRunPoint], fullSpeedBPM: Int, needed: Int) {
        guard
            let days = ColdRunDays(held: held, coldRuns: coldRuns, fullSpeedBPM: fullSpeedBPM),
            days.clean.count < needed
        else { return nil }
        self.needed = needed
        counted = days.clean
        isFirst = !days.anyTried
    }

    /// Which day today can be, what's left after it, and the last day
    /// counted, by `dates`: "Day 2 of 2: clean today and you can play
    /// Harbor Road. Day 1 was Dec 9."
    public func said(
        playing song: String, dates: Date.FormatStyle = .dateTime.month().day()
    ) -> String {
        let left = needed - number
        let after =
            switch left {
            case 0: ""
            case 1: " and on another day,"
            default: " and on \(left) more days,"
            }
        let day = "Day \(number) of \(needed): clean today\(after) and you can play \(song)."
        guard let last = counted.last else { return day }
        return day + " Day \(counted.count) was \(last.formatted(dates))."
    }

    /// Before the song's first cold run that can count, why it can, the
    /// method said once: "You've played Harbor Road clean 5 times in a row
    /// at full speed. Now the test: a clean cold run on 2 different days
    /// means you can play it." How the run is set up to count is the
    /// set-up's to say, right above it; the count after the song's name,
    /// as "1979 5 clean" reads as one number. Nil after, when the day said
    /// is enough.
    public func why(playing song: String) -> String? {
        guard isFirst else { return nil }
        return "You've played \(song) clean \(PracticeMethod.cleanInARow) times in a row at full "
            + "speed. Now the "
            + "test: a clean cold run on \(needed) different days means you can play it."
    }
}
