import Foundation

/// A day's cold run of a whole song: the day's first play, unwarmed, which
/// shows what stuck from the last day.
public struct ColdRunPoint: Equatable, Sendable {
    /// The start of the day.
    public let day: Date
    /// Beats per minute: the song's tempo at the speed played.
    public let bpm: Int
    /// Whether it was clean.
    public let isClean: Bool
    /// Whether the song's guitar part was heard or left for the person.
    public let guitar: GuitarPart

    /// A cold run on `day` at `bpm`, clean or not, with the guitar `guitar`.
    public init(day: Date, bpm: Int, isClean: Bool, guitar: GuitarPart) {
        self.day = day
        self.bpm = bpm
        self.isClean = isClean
        self.guitar = guitar
    }
}

extension Journal {
    /// Each song's cold run of the whole song each day in `interval` with
    /// a tempo, clean or not, the day's first, oldest first, by song path:
    /// where the song stood before warming up, which the held line, warm
    /// reps only, leaves out. A part's cold run is not the song's.
    public func coldRuns(
        for person: Person, in interval: DateInterval, calendar: Calendar = .current
    ) throws -> [String: [ColdRunPoint]] {
        var cold: [String: [Date: ColdRunPoint]] = [:]
        let parts = try partSteps(of: person)
        let guitarOff = try guitarOffRepIDs(of: person)
        for session in try sessions(for: person, in: interval) {
            guard let song = session.songPath else { continue }
            for step in session.orderedSteps
            where step.playsTheSessionsSong && !parts.contains(PartStep(step)) {
                for rep in step.orderedReps where rep.isColdRun {
                    guard let bpm = rep.tempoBPM else { continue }
                    let day = calendar.startOfDay(for: rep.playedAt)
                    // The day's first, should a day hold two.
                    guard cold[song]?[day] == nil else { continue }
                    cold[song, default: [:]][day] = ColdRunPoint(
                        day: day, bpm: bpm, isClean: rep.isClean,
                        guitar: guitarOff.contains(rep.id) ? .silent : .heard)
                }
            }
        }
        return cold.mapValues { days in days.values.sorted { $0.day < $1.day } }
    }
}
