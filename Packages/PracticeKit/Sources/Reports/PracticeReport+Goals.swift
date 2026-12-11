import Foundation
import Journal

extension PracticeReport {
    /// The songs a reviewer's goal with a number can be for: those the
    /// report's sessions practiced, by name, each once, A to Z.
    public var songsPracticed: [String] {
        Set(sessions.compactMap(\.song)).sorted()
    }
}

extension PracticeReport.SuggestedGoal.Target {
    /// The number to reach in a goal of `kind`, `number`, on `song` for a
    /// tempo or a clean streak; nil for a goal in words, a number not
    /// above zero, or a tempo or streak with no song.
    public init?(kind: Goal.Kind, number: Int?, song: String?) {
        guard let number, number > 0 else { return nil }
        switch (kind, song) {
        case (.tempo, let song?): self = .tempo(song: song, bpm: number)
        case (.streak, let song?): self = .cleanStreak(song: song, count: number)
        case (.time, _): self = .minutes(number)
        case (.tempo, nil), (.streak, nil), (.text, _): return nil
        }
    }

    /// The kind of Today's goal it is.
    public var kind: Goal.Kind {
        switch self {
        case .tempo: .tempo
        case .cleanStreak: .streak
        case .minutes: .time
        }
    }

    /// The number to reach: a tempo, clean runs in a row, or minutes.
    public var number: Int {
        switch self {
        case .tempo(_, let bpm): bpm
        case .cleanStreak(_, let count): count
        case .minutes(let minutes): minutes
        }
    }

    /// The song a tempo or streak is on, by name; nil for minutes.
    public var song: String? {
        switch self {
        case .tempo(let song, _), .cleanStreak(let song, _): song
        case .minutes: nil
        }
    }
}
