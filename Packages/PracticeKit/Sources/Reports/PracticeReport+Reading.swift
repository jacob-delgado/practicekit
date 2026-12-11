import Foundation
import Journal
import Practice
import Theory

extension PracticeReport.Step {
    /// What the step came to, for a teacher to judge readiness by: a
    /// review's run through or the cold run, then each clean and each
    /// missed rep's tempo over the step's own stretch of the song, then
    /// what else its reps were over, then its minutes of chord changes.
    /// "Cold run clean at 60 BPM ·
    /// clean at 61, 63, 65, 65 BPM · miss at 67 BPM · loop 1:02–1:08: 5
    /// clean at 70 BPM, 1 miss, 8 min"; from a report made before reps
    /// were kept, its tally's line. Nil when nothing was played or timed.
    public var line: String? {
        guard let reps else { return tally.line }
        // The run through, its first rep, is said on its own.
        let after = runThrough == nil ? reps : Array(reps.dropFirst())
        let warm = after.filter { !$0.isColdRun && $0.isOwn }
        let parts =
            (runThrough.map { [$0.line] } ?? [])
            + reps.filter(\.isColdRun).map { Self.coldRun($0, lastHeldBPM: lastHeldBPM) }
            + [
                Self.say(clean: warm.filter(\.isClean)),
                Self.say(misses: warm.filter { !$0.isClean }),
            ].compactMap { $0 }
            + tally.passages.map(\.line)
            + (runThrough?.onceMoreLine.map { [$0] } ?? [])
            + tally.changeLines
        guard let first = parts.first else { return nil }
        return ([first.prefix(1).uppercased() + first.dropFirst()] + parts.dropFirst())
            .joined(separator: " · ")
    }

    /// "cold run clean at 60 BPM", or without a tempo "cold run not
    /// clean"; slower than `lastHeld`, the tempo last held, "cold run
    /// clean at 64 BPM (last held 70)", as a clean one under it would read
    /// as a success; played in another key, "cold run clean at 60 BPM, a
    /// half step up", which isn't the song in the band's key.
    private static func coldRun(_ rep: PracticeReport.Rep, lastHeldBPM lastHeld: Int?) -> String {
        var tempo = ""
        if let bpm = rep.tempoBPM {
            tempo = " at \(bpm) BPM"
            if let lastHeld, bpm < lastHeld { tempo += " (last held \(lastHeld))" }
        }
        return "cold run \(rep.isClean ? "clean" : "not clean")" + tempo
            + (rep.keyShift?.said.map { ", with Key \($0)" } ?? "")
    }

    /// Clean `reps`: "clean at 61, 63 BPM" when each has a tempo, "2
    /// clean" when none has, "2 clean, 1 at 70 BPM" between; nil for none.
    private static func say(clean reps: [PracticeReport.Rep]) -> String? {
        say(reps, as: "clean", counted: { "\($0) clean" })
    }

    /// Reps not clean, as the button names them: "miss at 67 BPM",
    /// "misses at 67, 70 BPM", "1 miss", "2 misses, 1 at 70 BPM".
    private static func say(misses reps: [PracticeReport.Rep]) -> String? {
        say(reps, as: reps.count == 1 ? "miss" : "misses", counted: { StepTally.misses($0) })
    }

    /// `reps` as `word` says their tempos, `counted` their number; nil for
    /// none.
    private static func say(
        _ reps: [PracticeReport.Rep], as word: String, counted: (Int) -> String
    ) -> String? {
        guard !reps.isEmpty else { return nil }
        let tempos = reps.compactMap(\.tempoBPM)
        if tempos.isEmpty { return counted(reps.count) }
        let list = "\(listing(tempos)) BPM"
        return tempos.count == reps.count
            ? "\(word) at \(list)" : "\(counted(reps.count)), \(tempos.count) at \(list)"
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

/// A song's tempo held for clean runs in a row on each day it held one,
/// for the top of a review: the method's measure, where one lucky run
/// would overstate it.
public struct TempoTrend: Equatable, Sendable {
    /// A day and the tempo held on it.
    public struct Day: Equatable, Sendable {
        /// The start of the day.
        public let day: Date
        /// The fastest tempo held that day, in BPM.
        public let bpm: Int
    }

    /// The song, by name.
    public let song: String
    /// The days it held a tempo, oldest first.
    public let days: [Day]
    /// Its tempo at full speed, if known.
    public let fullSpeedBPM: Int?
    /// The calendar its days are named in: the person's.
    let calendar: Calendar

    /// "Basket Case (full speed 92 BPM): 64 BPM on Dec 7 (70%), 72 BPM on
    /// Dec 9 (78%)"; without a full speed, "Basket Case: 64 BPM on Dec 7".
    public var line: String {
        let style = Date.FormatStyle(
            locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone
        ).month(.abbreviated).day()
        let days = days.map { day in
            "\(day.bpm) BPM on \(day.day.formatted(style))"
                + (fullSpeedBPM.map {
                    FullSpeedShare(bpm: day.bpm, fullSpeedBPM: $0).map { " (\($0.said))" } ?? ""
                } ?? "")
        }
        let song = fullSpeedBPM.map { "\(song) (full speed \($0) BPM)" } ?? song
        return "\(song): " + days.joined(separator: ", ")
    }
}

extension PracticeReport {
    /// Each song's tempo held for clean runs in a row of the whole song,
    /// each day it held one, by song name, as Progress charts it; a song
    /// that held none left out. Days are the person's, in their time
    /// zone. A report from before held tempos were kept has none, and a
    /// tempo or full speed of no BPM at all, as a report from another Mac
    /// can say, is none.
    public func tempoTrends() -> [TempoTrend] {
        let calendar = calendar
        let bySong = Dictionary(grouping: sessions.filter { $0.song != nil }) { $0.song ?? "" }
        return bySong.keys.sorted().compactMap { song in
            let sessions = bySong[song, default: []].sorted { $0.startedAt < $1.startedAt }
            let days = Dictionary(grouping: sessions) { calendar.startOfDay(for: $0.startedAt) }
            let held = days.keys.sorted().compactMap { day in
                days[day, default: []].compactMap(\.heldBPM).filter { $0 > 0 }.max().map {
                    TempoTrend.Day(day: day, bpm: $0)
                }
            }
            guard !held.isEmpty else { return nil }
            return TempoTrend(
                song: song, days: held,
                fullSpeedBPM: sessions.compactMap(\.fullSpeedBPM).last { $0 > 0 },
                calendar: calendar)
        }
    }
}
