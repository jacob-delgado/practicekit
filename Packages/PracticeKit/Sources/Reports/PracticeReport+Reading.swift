import Foundation
import Practice

extension PracticeReport.Step {
    /// What the step came to, for a teacher to judge readiness by: the
    /// cold run, then each clean and each missed rep's tempo over the
    /// step's own stretch of the song, then what else its reps were over,
    /// then its minutes of chord changes. "Cold run clean at 60 BPM ·
    /// clean at 61, 63, 65, 65 BPM · missed at 67 BPM · loop 1:02–1:08: 5
    /// clean at 70 BPM, 1 missed, 8 min"; from a report made before reps
    /// were kept, its tally's line. Nil when nothing was played or timed.
    public var line: String? {
        guard let reps else { return tally.line }
        let warm = reps.filter { !$0.isColdRun && $0.isOwn }
        let parts =
            reps.filter(\.isColdRun).map(Self.coldRun)
            + [
                Self.say("clean", warm.filter(\.isClean)),
                Self.say("missed", warm.filter { !$0.isClean }),
            ].compactMap { $0 }
            + tally.passages.map(\.line)
            + tally.changeLines
        guard let first = parts.first else { return nil }
        return ([first.prefix(1).uppercased() + first.dropFirst()] + parts.dropFirst())
            .joined(separator: " · ")
    }

    /// "cold run clean at 60 BPM", or without a tempo "cold run missed".
    private static func coldRun(_ rep: PracticeReport.Rep) -> String {
        "cold run \(rep.isClean ? "clean" : "missed")"
            + (rep.tempoBPM.map { " at \($0) BPM" } ?? "")
    }

    /// `reps` as `word` says them: "clean at 61, 63 BPM" when each has a
    /// tempo, "2 clean" when none has, "2 clean, 1 at 70 BPM" between;
    /// nil for none.
    private static func say(_ word: String, _ reps: [PracticeReport.Rep]) -> String? {
        guard !reps.isEmpty else { return nil }
        let tempos = reps.compactMap(\.tempoBPM)
        if tempos.isEmpty { return "\(reps.count) \(word)" }
        let list = "\(listing(tempos)) BPM"
        return tempos.count == reps.count
            ? "\(word) at \(list)" : "\(reps.count) \(word), \(tempos.count) at \(list)"
    }

    /// The tempos in the order played, three or more alike in a row as
    /// one: "61, 63, 65, 65", "80 ×6".
    private static func listing(_ tempos: [Int]) -> String {
        var runs: [(tempo: Int, count: Int)] = []
        for tempo in tempos {
            if let last = runs.last, last.tempo == tempo {
                runs[runs.count - 1].count += 1
            } else {
                runs.append((tempo, 1))
            }
        }
        return runs.flatMap { run in
            run.count >= 3
                ? ["\(run.tempo) ×\(run.count)"]
                : Array(repeating: "\(run.tempo)", count: run.count)
        }
        .joined(separator: ", ")
    }
}

extension PracticeReport {
    /// The takes heard under `session`: those of its song recorded that
    /// day, at or after it began, and before the next session of that
    /// song began.
    public func recordings(of session: Session, calendar: Calendar = .current) -> [Recording] {
        recordings.filter { self.session(of: $0, calendar: calendar)?.id == session.id }
    }

    /// The takes no session claims, heard on their own.
    public func recordingsOutsideSessions(calendar: Calendar = .current) -> [Recording] {
        recordings.filter { session(of: $0, calendar: calendar) == nil }
    }

    /// The session `recording` is heard under: the last of its song that
    /// began that day, at or before it.
    private func session(of recording: Recording, calendar: Calendar) -> Session? {
        sessions.filter { session in
            session.song == recording.song && session.startedAt <= recording.recordedAt
                && calendar.isDate(session.startedAt, inSameDayAs: recording.recordedAt)
        }
        .max { $0.startedAt < $1.startedAt }
    }
}

/// A song's best clean tempo on each day it was practiced, for the top of
/// a review.
public struct TempoTrend: Equatable, Sendable {
    /// The song, by name.
    public let song: String
    /// Its best clean tempo each day, oldest first.
    public let bests: [Int]
    /// Its tempo at full speed, if known.
    public let fullSpeedBPM: Int?

    /// "Basket Case: 58, 61, 65 BPM (full speed 92 BPM)".
    public var line: String {
        "\(song): \(bests.map(String.init).joined(separator: ", ")) BPM"
            + (fullSpeedBPM.map { " (full speed \($0) BPM)" } ?? "")
    }
}

extension PracticeReport {
    /// Each song's best clean tempo by day, by song name: from the steps
    /// that play the session's song, cold runs aside; a day with no clean
    /// tempo left out, and a song with none.
    public func tempoTrends(calendar: Calendar = .current) -> [TempoTrend] {
        let bySong = Dictionary(grouping: sessions.filter { $0.song != nil }) { $0.song ?? "" }
        return bySong.keys.sorted().compactMap { song in
            let sessions = bySong[song, default: []].sorted { $0.startedAt < $1.startedAt }
            let days = Dictionary(grouping: sessions) { calendar.startOfDay(for: $0.startedAt) }
            let bests = days.keys.sorted().compactMap { day in
                days[day, default: []].compactMap(\.bestCleanTempo).max()
            }
            guard !bests.isEmpty else { return nil }
            return TempoTrend(
                song: song, bests: bests,
                fullSpeedBPM: sessions.last { $0.fullSpeedBPM != nil }?.fullSpeedBPM)
        }
    }
}

extension PracticeReport.Session {
    /// The fastest clean rep over its step's own stretch, cold runs aside,
    /// of the steps that play the session's song; from a report made
    /// before reps were kept, the top of each step's clean tempos.
    fileprivate var bestCleanTempo: Int? {
        steps.filter(\.playsTheSessionsSong).compactMap { step in
            guard let reps = step.reps else { return step.cleanTempos?.upperBound }
            return reps.filter { $0.isClean && !$0.isColdRun && $0.isOwn }.compactMap(\.tempoBPM)
                .max()
        }
        .max()
    }
}

extension PracticeReport.Step {
    /// Whether it plays the session's song: not a drill, and not a review,
    /// which can play another.
    fileprivate var playsTheSessionsSong: Bool {
        guard let kind = StepKind(rawValue: kind) else { return false }
        return kind.playsSong && kind != .review
    }
}
