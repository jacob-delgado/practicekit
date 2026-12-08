import Foundation

/// The tempo held for clean runs in a row each day: each song's, for runs
/// of the whole song, and each of its sections', counted apart.
public struct HeldTempoLines: Equatable, Sendable {
    /// Each song's line, by song path, oldest day first.
    public let songs: [String: [DayTempo]]
    /// Each song's sections with a line, by song path, in the order their
    /// lines start.
    public let sections: [String: [SectionTempos]]

    /// Collects the best tempo held each day, line by line.
    struct Builder {
        private var songs: [String: [Date: Int]] = [:]
        private var sections: [String: [String: [Date: Int]]] = [:]
        private var names: [String: String] = [:]

        /// `bpm` was held on `day` over `coverage` of `song`; a section is
        /// named as it was in the latest held.
        mutating func hold(_ bpm: Int, on day: Date, over coverage: RepCoverage, of song: String) {
            switch coverage {
            case .wholeSong:
                songs[song, default: [:]][day] = max(songs[song]?[day] ?? bpm, bpm)
            case .section(let id, let name):
                let best = sections[song]?[id]?[day] ?? bpm
                sections[song, default: [:]][id, default: [:]][day] = max(best, bpm)
                names[id] = name
            case .loop:
                return
            }
        }

        var lines: HeldTempoLines {
            HeldTempoLines(
                songs: songs.mapValues(Self.days),
                sections: sections.mapValues { byID in
                    byID.map { id, days in
                        SectionTempos(id: id, name: names[id] ?? "", days: Self.days(days))
                    }
                    .sorted {
                        ($0.days.first?.day ?? .distantPast, $0.id) < (
                            $1.days.first?.day ?? .distantPast, $1.id
                        )
                    }
                })
        }

        private static func days(_ days: [Date: Int]) -> [DayTempo] {
            days.sorted { $0.key < $1.key }.map { DayTempo(day: $0.key, bpm: $0.value) }
        }
    }
}

/// One section's tempo held for clean runs in a row of it, each day.
public struct SectionTempos: Equatable, Sendable {
    /// The section's identity.
    public let id: String
    /// Its name, as it was when last held.
    public let name: String
    /// The tempo held each day, oldest first.
    public let days: [DayTempo]

    /// The section `id`, called `name`, held at `days`.
    public init(id: String, name: String, days: [DayTempo]) {
        self.id = id
        self.name = name
        self.days = days
    }
}
