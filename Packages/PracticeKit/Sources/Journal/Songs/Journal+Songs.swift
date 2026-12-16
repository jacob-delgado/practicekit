import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// The status of every song `person` has placed.
    public func statuses(for person: Person) throws -> [SongID: SongProgress.Status] {
        Dictionary(
            try progress(of: person).map { ($0.songID, $0.status) },
            uniquingKeysWith: { first, _ in first })
    }

    /// When each song `person` has placed reached its status: for
    /// "Mastered November 20".
    public func statusDates(for person: Person) throws -> [SongID: Date] {
        Dictionary(
            try progress(of: person).map { ($0.songID, $0.changedAt) },
            uniquingKeysWith: { first, _ in first })
    }

    /// When each song `person` can play came into Can play: from outside
    /// it, the latest time; moved within it, when it first came.
    public func canPlayDates(for person: Person) throws -> [SongID: Date] {
        Dictionary(
            try progress(of: person).filter(\.status.canPlay).map {
                ($0.songID, $0.cameIntoCanPlayAt ?? $0.changedAt)
            },
            uniquingKeysWith: { first, _ in first })
    }

    /// Every song `person` has placed, through the person's own link.
    private func progress(of person: Person) throws -> [SongProgress] {
        let personID = person.persistentModelID
        return try context.fetch(
            FetchDescriptor<SongProgress>(
                predicate: #Predicate { $0.person.persistentModelID == personID }))
    }

    /// Moves `song` to `status` for `person`, keeping when it first
    /// reached Can play; into Can play from outside it, notes when it came
    /// (``canPlayDates(for:)``). Moved within Can play, a song there since
    /// before that was kept keeps the date it had: its last change.
    public func setStatus(
        _ status: SongProgress.Status, of song: SongID, for person: Person, at date: Date = .now
    ) throws {
        try write { try changeStatus(status, of: song, for: person, at: date) }
    }

    /// ``setStatus(_:of:for:at:)``'s change, within a write.
    func changeStatus(
        _ status: SongProgress.Status, of song: SongID, for person: Person, at date: Date = .now
    ) throws {
        let record = try record(of: song)
        let personID = person.persistentModelID
        let recordID = record.persistentModelID
        var descriptor = FetchDescriptor<SongProgress>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.song.persistentModelID == recordID
            })
        descriptor.fetchLimit = 1
        guard let progress = try context.fetch(descriptor).first else {
            return context.insert(
                SongProgress(person: person, song: record, status: status, at: date))
        }
        let couldPlay = progress.status.canPlay
        if status.canPlay, couldPlay {
            progress.cameIntoCanPlayAt = progress.cameIntoCanPlayAt ?? progress.changedAt
        } else if status.canPlay {
            progress.cameIntoCanPlayAt = date
        }
        progress.statusValue = status.rawValue
        progress.changedAt = date
        if status.canPlay, progress.canPlaySince == nil { progress.canPlaySince = date }
    }

    /// Records `seconds` of `person` playing `song` outside a session (nil
    /// for free play on Play, with no song). Returns the record, or nil for
    /// under a second, which is not kept.
    @discardableResult
    public func recordPlay(
        of song: SongID?, for person: Person, from start: Date, seconds: Double
    ) throws -> PlayTime? {
        return try write {
            guard seconds >= 1 else { return nil }
            let play = PlayTime(
                person: person, song: try song.map(record(of:)), startedAt: start,
                seconds: seconds)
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
        let personID = person.persistentModelID
        return try context.fetch(
            FetchDescriptor<PlayTime>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && $0.countsAsPractice
                        && $0.startedAt >= start && $0.startedAt < end
                },
                sortBy: [SortDescriptor(\.startedAt)]))
    }

    /// Moves what is kept at the tempo of `song` by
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
        ofSong song: SongID, items: Set<String>, by change: FullSpeedChange,
        recordedBefore date: Date
    ) throws -> MovedTempos {
        return try write {
            let reps = try steps(playing: song, items: items).flatMap { $0.reps ?? [] }
                .filter { $0.playedAt < date }
            let goals = try tempoGoals(on: items).filter { goal, _ in goal.createdAt < date }
            let before = MovedTempos(
                song: song, items: items, change: change, runs: reps, goals: goals)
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
            let reps = try steps(playing: moved.song, items: moved.items).flatMap {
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

    /// The best clean run's tempo on `song`, of anyone's
    /// runs a correction of its tempo moves
    /// (``rescaleTempos(ofSong:items:by:recordedBefore:)``); nil with
    /// none. `items` are the keys reviews name the song and its parts by.
    public func bestCleanTempo(ofSong song: SongID, items: Set<String>) throws -> Int? {
        try steps(playing: song, items: items).flatMap { $0.reps ?? [] }
            .filter(\.isClean).compactMap(\.tempoBPM).max()
    }

    /// How many tempos a correction of `song` moves: its runs with a tempo
    /// and the tempo goals on it or its parts (`items`).
    public func tempoValuesMoved(bySong song: SongID, items: Set<String>) throws -> Int {
        let runs = try steps(playing: song, items: items).flatMap { $0.reps ?? [] }
        return runs.count { $0.tempoBPM != nil } + (try tempoGoals(on: items).count)
    }

    /// The steps of anyone's sessions that played `song`: those on the
    /// song of a session on it, and reviews of it or its parts (`items`)
    /// in any session.
    private func steps(playing song: SongID, items: Set<String>) throws -> [SessionStep] {
        let sessions = try sessions(on: song)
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

    /// The sessions of anyone on `song`.
    private func sessions(on song: SongID) throws -> [PracticeSession] {
        guard let recordID = try existingRecord(of: song)?.persistentModelID else { return [] }
        return try context.fetch(
            FetchDescriptor<PracticeSession>(
                predicate: #Predicate { $0.song?.persistentModelID == recordID }))
    }

    /// The songs `person` has spent time with, the latest first, each
    /// once: in a finished session, or played outside one. For "Continue
    /// Harbor Road" with no song chosen.
    public func songsByLastTime(for person: Person) throws -> [SongID] {
        let personID = person.id
        let sessions = try context.fetch(
            FetchDescriptor<PracticeSession>(predicate: #Predicate { $0.endedAt != nil })
        )
        .filter { $0.person?.id == personID }
        .compactMap { session in session.songID.map { (song: $0, at: session.startedAt) } }
        let player = person.persistentModelID
        let plays = try context.fetch(
            FetchDescriptor<PlayTime>(
                predicate: #Predicate { $0.person.persistentModelID == player && $0.song != nil })
        )
        .compactMap { play in play.songID.map { (song: $0, at: play.startedAt) } }
        var seen = Set<SongID>()
        return (sessions + plays).sorted { $0.at > $1.at }.map(\.song).filter {
            seen.insert($0).inserted
        }
    }

    /// The time `person` has spent on `song`, and how often they came back
    /// to it once they could play it.
    public func time(on song: SongID, for person: Person) throws -> SongTime {
        guard let record = try existingRecord(of: song) else {
            return SongTime(practiceSeconds: 0, playingSeconds: 0, revisits: 0)
        }
        let personID = person.id
        let sessions = try sessions(on: song).filter {
            $0.endedAt != nil && $0.person?.id == personID
        }
        let (player, recordID) = (person.persistentModelID, record.persistentModelID)
        let plays = try context.fetch(
            FetchDescriptor<PlayTime>(
                predicate: #Predicate {
                    $0.person.persistentModelID == player
                        && $0.song?.persistentModelID == recordID
                }))
        let since = try progress(of: person).first { $0.songID == song }?.canPlaySince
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
