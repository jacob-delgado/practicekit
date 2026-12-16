import Foundation
import SwiftData

extension Journal {
    /// The status of every song `person` has placed, by song path.
    public func statuses(for person: Person) throws -> [String: SongProgress.Status] {
        let personID = person.id
        let all = try context.fetch(FetchDescriptor<SongProgress>()).filter {
            $0.person?.id == personID
        }
        return Dictionary(
            all.map { ($0.songPath, $0.status) }, uniquingKeysWith: { first, _ in first })
    }

    /// When each song `person` has placed reached its status, by song path:
    /// for "Mastered November 20".
    public func statusDates(for person: Person) throws -> [String: Date] {
        let personID = person.id
        let all = try context.fetch(FetchDescriptor<SongProgress>()).filter {
            $0.person?.id == personID
        }
        return Dictionary(
            all.map { ($0.songPath, $0.changedAt) }, uniquingKeysWith: { first, _ in first })
    }

    /// Moves `songPath` to `status` for `person`, keeping when it first
    /// reached Can play; into Can play from outside it, notes when it came
    /// (``canPlayDates(for:)``). Moved within Can play, a song there since
    /// before that was kept keeps the date it had: its last change.
    public func setStatus(
        _ status: SongProgress.Status, of songPath: String, for person: Person, at date: Date = .now
    ) throws {
        try write { try changeStatus(status, of: songPath, for: person, at: date) }
    }

    /// ``setStatus(_:of:for:at:)``'s change, within a write.
    func changeStatus(
        _ status: SongProgress.Status, of songPath: String, for person: Person, at date: Date = .now
    ) throws {
        let personID = person.id
        let existing = try context.fetch(
            FetchDescriptor<SongProgress>(predicate: #Predicate { $0.songPath == songPath })
        )
        .first { $0.person?.id == personID }
        let couldPlay = existing?.status.canPlay ?? false
        let lastChanged = existing?.changedAt
        if let progress = existing {
            progress.statusValue = status.rawValue
            progress.changedAt = date
            if status.canPlay, progress.canPlaySince == nil { progress.canPlaySince = date }
        } else {
            context.insert(
                SongProgress(person: person, songPath: songPath, status: status, at: date))
        }
        if status.canPlay, couldPlay, let lastChanged {
            try keepCanPlayDate(songPath, for: personID, from: lastChanged)
        } else if status.canPlay {
            try noteCanPlay(songPath, for: personID, at: date)
        }
    }

    /// Records `seconds` of `person` playing `songPath` outside a session
    /// ("" for free play on Play, with no song). Returns the record, or nil
    /// for under a second, which is not kept.
    @discardableResult
    public func recordPlay(
        of songPath: String, for person: Person, from start: Date, seconds: Double
    ) throws -> PlayTime? {
        return try write {
            guard seconds >= 1 else { return nil }
            let play = PlayTime(
                person: person, songPath: songPath, startedAt: start, seconds: seconds)
            context.insert(play)
            return play
        }
    }

    /// Counts `play` as practice (docs/design.md, *Play*: "Count this as
    /// practice"): its time joins the day's practice, makes the day a
    /// practice day for the streak, and is a song's practice, not its
    /// playing.
    public func countAsPractice(_ play: PlayTime) throws {
        try write {
            play.countsAsPractice = true
        }
    }

    /// `person`'s plays in `interval` that they counted as practice.
    func countedPlays(for person: Person, in interval: DateInterval) throws -> [PlayTime] {
        let start = interval.start
        let end = interval.end
        let personID = person.id
        return try context.fetch(
            FetchDescriptor<PlayTime>(
                predicate: #Predicate {
                    $0.countsAsPractice && $0.startedAt >= start && $0.startedAt < end
                },
                sortBy: [SortDescriptor(\.startedAt)])
        ).filter { $0.person?.id == personID }
    }

    /// Moves what is kept at the tempo of the song at `songPath` by
    /// `change`, its corrected full speed, for everyone, in one save: the
    /// tempo of every run that played it, and the tempo goals on it or its
    /// parts, so a run at half the old tempo is still half speed and one
    /// below full speed stays below it. `items` are the keys goals and
    /// reviews name the song and its parts by. A run to the click (a
    /// scale, a warm-up) is left as it was played. Only runs played and
    /// goals set before `date`, when the song's tempo changed, move; one
    /// since was kept at the new tempo already (as when the new tempo was
    /// saved but its runs could only move on a later try). Everything
    /// is read before anything changes, so a read that fails changes
    /// nothing. Returns what moved, as it was, for
    /// ``restoreTempos(_:recordedBefore:)``.
    @discardableResult
    public func rescaleTempos(
        ofSong songPath: String, items: Set<String>, by change: FullSpeedChange,
        recordedBefore date: Date
    ) throws -> MovedTempos {
        return try write {
            let reps = try steps(playing: songPath, items: items).flatMap { $0.reps ?? [] }
                .filter { $0.playedAt < date }
            let goals = try tempoGoals(on: items).filter { goal, _ in goal.createdAt < date }
            let before = MovedTempos(
                songPath: songPath, items: items, change: change, runs: reps, goals: goals)
            for rep in reps {
                rep.tempoBPM = rep.tempoBPM.map(change.moved)
            }
            for (goal, target) in goals {
                Self.move(goal, target, by: change)
            }
            return before
        }
    }

    /// Moves a tempo goal's target, and the tempo its words name, by
    /// `change`.
    private static func move(_ goal: Goal, _ target: GoalTarget, by change: FullSpeedChange) {
        let tempo = change.moved(target.value)
        goal.text = goal.text.replacing("at \(target.value) BPM", with: "at \(tempo) BPM")
        target.value = tempo
    }

    /// Puts back exactly what a correction moved (`moved`, from
    /// ``rescaleTempos(ofSong:items:by:recordedBefore:)``), and moves what
    /// was kept at the new tempo since (a run played, a goal set) back by
    /// the change undone, in one save. A run or goal deleted since is
    /// skipped, not an error. Only what was played or set before `date`,
    /// when the song's tempo was put back, moves back; one since was kept
    /// at the old tempo already (as when the tempo was put back but its
    /// runs could only follow on a later try). Everything is read before
    /// anything changes, so a read that fails changes nothing.
    public func restoreTempos(_ moved: MovedTempos, recordedBefore date: Date) throws {
        try write {
            let reps = try steps(playing: moved.songPath, items: moved.items).flatMap {
                $0.reps ?? []
            }
            let goals = try tempoGoals(on: moved.items)
            let undone = FullSpeedChange(from: moved.change.new, to: moved.change.old)
            for rep in reps {
                if let was = moved.runTempos[rep.id] {
                    rep.tempoBPM = was
                } else if let undone, rep.playedAt < date {
                    rep.tempoBPM = rep.tempoBPM.map(undone.moved)
                }
            }
            for (goal, target) in goals {
                if let was = moved.goalTempos[goal.id] {
                    goal.text = was.text
                    target.value = was.target
                } else if let undone, goal.createdAt < date {
                    Self.move(goal, target, by: undone)
                }
            }
        }
    }

    /// The best clean run's tempo on the song at `songPath`, of anyone's
    /// runs a correction of its tempo moves
    /// (``rescaleTempos(ofSong:items:by:recordedBefore:)``); nil with
    /// none. `items` are the keys reviews name the song and its parts by.
    public func bestCleanTempo(ofSongAt songPath: String, items: Set<String>) throws -> Int? {
        try steps(playing: songPath, items: items).flatMap { $0.reps ?? [] }
            .filter(\.isClean).compactMap(\.tempoBPM).max()
    }

    /// How many tempos a correction of the song at `songPath` moves: its
    /// runs with a tempo and the tempo goals on it or its parts (`items`).
    public func tempoValuesMoved(bySongAt songPath: String, items: Set<String>) throws -> Int {
        let runs = try steps(playing: songPath, items: items).flatMap { $0.reps ?? [] }
        return runs.count { $0.tempoBPM != nil } + (try tempoGoals(on: items).count)
    }

    /// The steps of anyone's sessions that played the song at `songPath`:
    /// those on the song of a session on it, and reviews of it or its parts
    /// (`items`) in any session.
    private func steps(playing songPath: String, items: Set<String>) throws -> [SessionStep] {
        let sessions = try context.fetch(
            FetchDescriptor<PracticeSession>(predicate: #Predicate { $0.songPath == songPath }))
        var steps = Dictionary(
            sessions.flatMap(\.orderedSteps).filter(\.playsTheSessionsSong).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first })
        let reviews = try context.fetch(FetchDescriptor<StepDetail>())
            .filter { $0.item.map(items.contains) == true }
        for detail in reviews {
            let sessionID = detail.sessionID
            let session = try context.fetch(
                FetchDescriptor<PracticeSession>(predicate: #Predicate { $0.id == sessionID })
            ).first
            guard let step = session?.orderedSteps.first(where: { $0.order == detail.order })
            else { continue }
            steps[step.id] = step
        }
        return Array(steps.values)
    }

    /// The tempo goals on `items`, each with its target: the number, and
    /// the tempo its words name ("at 92 BPM").
    private func tempoGoals(on items: Set<String>) throws -> [(Goal, GoalTarget)] {
        let goalIDs = Set(
            try context.fetch(FetchDescriptor<GoalItem>()).filter { items.contains($0.key) }
                .map(\.goalID))
        let tempoGoals = try context.fetch(FetchDescriptor<Goal>()).filter {
            goalIDs.contains($0.id) && $0.kind == .tempo
        }
        let byID = Dictionary(
            tempoGoals.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return try context.fetch(FetchDescriptor<GoalTarget>()).compactMap { target in
            byID[target.goalID].map { ($0, target) }
        }
    }

    /// The songs `person` has spent time with, by path, the latest first,
    /// each once: in a finished session, or played outside one. For
    /// "Continue Harbor Road" with no song chosen.
    public func songsByLastTime(for person: Person) throws -> [String] {
        let personID = person.id
        let sessions = try context.fetch(
            FetchDescriptor<PracticeSession>(predicate: #Predicate { $0.endedAt != nil })
        )
        .filter { $0.person?.id == personID }
        .compactMap { session in session.songPath.map { (path: $0, at: session.startedAt) } }
        let plays = try context.fetch(
            FetchDescriptor<PlayTime>(predicate: #Predicate { !$0.songPath.isEmpty })
        )
        .filter { $0.person?.id == personID }
        .map { (path: $0.songPath, at: $0.startedAt) }
        var seen = Set<String>()
        return (sessions + plays).sorted { $0.at > $1.at }.map(\.path).filter {
            seen.insert($0).inserted
        }
    }

    /// The time `person` has spent on `songPath`, and how often they came
    /// back to it once they could play it.
    public func time(on songPath: String, for person: Person) throws -> SongTime {
        let personID = person.id
        let sessions = try context.fetch(
            FetchDescriptor<PracticeSession>(
                predicate: #Predicate { $0.songPath == songPath && $0.endedAt != nil })
        ).filter { $0.person?.id == personID }
        let plays = try context.fetch(
            FetchDescriptor<PlayTime>(predicate: #Predicate { $0.songPath == songPath })
        )
        .filter { $0.person?.id == personID }
        let since = try context.fetch(
            FetchDescriptor<SongProgress>(predicate: #Predicate { $0.songPath == songPath })
        )
        .first { $0.person?.id == personID }?.canPlaySince
        let revisits =
            since.map { since in
                sessions.filter { $0.startedAt > since }.count
                    + plays.filter { $0.startedAt > since }.count
            } ?? 0
        let counted = plays.filter(\.countsAsPractice)
        return SongTime(
            practiceSeconds: sessions.compactMap(\.practicedSeconds).reduce(0, +)
                + counted.map(\.seconds).reduce(0, +),
            playingSeconds: plays.filter { !$0.countsAsPractice }.map(\.seconds).reduce(0, +),
            revisits: revisits)
    }
}
