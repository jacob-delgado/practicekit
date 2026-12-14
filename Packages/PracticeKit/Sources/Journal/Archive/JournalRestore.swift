import Foundation
import SwiftData

extension Journal {
    /// Why a backup could not be restored.
    public enum RestoreFailure: Error, Equatable {
        /// It was made by a newer PracticeKit than this one.
        case newerVersion(Int)
    }

    /// What a restore did.
    public struct Restored: Equatable, Sendable {
        /// The records added, or that moved a song or changed a reply's
        /// item.
        public let records: Int
        /// The reviewers' comments and suggestions removed here, as a
        /// later reply in the backup took them back.
        public let takenBack: Int
    }

    /// Adds what `archive` holds and this journal does not: records are
    /// matched by identity, so restoring the same backup twice, or onto the
    /// journal it came from, adds nothing. A song both have placed goes
    /// where it was moved later, with its date in Can play. A backup from
    /// before the seven-note scales' numbered positions were rebuilt brings
    /// no progress on them, as the journal forgot its own. A reviewer's
    /// comment or suggestion both have stands as its later copy, as a
    /// reply taken in does (``restoreReplies(_:)``), and one a later reply
    /// took back is removed. Returns how many records were added, or
    /// moved a song or changed a reply's item, and how many items were
    /// taken back. All of it or none: a throw part way, a save that
    /// failed included, leaves the journal as it was.
    @discardableResult
    public func restore(_ backup: JournalArchive) throws -> Restored {
        guard backup.version <= JournalArchive.currentVersion else {
            throw RestoreFailure.newerVersion(backup.version)
        }
        return try atomically { try restoreRecords(of: backup.restorable) }
    }

    /// Adds what `archive`, as it means now, holds and this journal does
    /// not, then saves it.
    private func restoreRecords(of archive: JournalArchive) throws -> Restored {
        func ids<T: PersistentModel>(_ type: T.Type, _ id: (T) -> UUID) throws -> Set<UUID> {
            Set(try context.fetch(FetchDescriptor<T>()).map(id))
        }
        var people = Dictionary(
            try context.fetch(FetchDescriptor<Person>()).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first })
        var added = 0
        for record in archive.people where people[record.id] == nil {
            let person = Person(name: record.name, role: .student, color: record.color)
            person.id = record.id
            person.roleValue = record.role
            person.createdAt = record.createdAt
            context.insert(person)
            people[record.id] = person
            added += 1
        }
        added += try restoreSessions(
            archive.sessions, people: people, existing: ids(PracticeSession.self, \.id))
        let goalIDs = try ids(Goal.self, \.id)
        for record in archive.goals where !goalIDs.contains(record.id) {
            guard let person = record.personID.flatMap({ people[$0] }) else { continue }
            let goal = Goal(
                person: person, day: record.day, kind: Goal.Kind(rawValue: record.kind) ?? .text,
                text: record.text,
                source: Goal.Source(rawValue: record.source) ?? .person)
            goal.id = record.id
            goal.isDone = record.isDone
            goal.createdAt = record.createdAt
            context.insert(goal)
            if let target = record.target {
                context.insert(GoalTarget(goalID: record.id, personID: person.id, value: target))
            }
            if let item = record.item {
                context.insert(GoalItem(goalID: record.id, personID: person.id, key: item))
            }
            if let due = record.dueBy {
                context.insert(GoalDueDay(goalID: record.id, personID: person.id, day: due))
            }
            added += 1
        }
        added += try restoreSongs(archive, people: people)
        added += try restoreSkills(archive)
        let replies = try restoreReplies(archive)
        try commit()
        return Restored(records: added + replies.records, takenBack: replies.takenBack)
    }

    private func restoreSessions(
        _ records: [JournalArchive.SessionRecord], people: [UUID: Person], existing: Set<UUID>
    ) throws -> Int {
        var added = 0
        for record in records where !existing.contains(record.id) {
            guard let person = record.personID.flatMap({ people[$0] }) else { continue }
            let session = PracticeSession(
                person: person, plannedMinutes: record.plannedMinutes, songPath: record.songPath,
                startedAt: record.startedAt)
            session.id = record.id
            session.endedAt = record.endedAt
            session.pausedSeconds = record.pausedSeconds
            session.feelingValue = record.feeling
            session.note = record.note
            context.insert(session)
            for stepRecord in record.steps {
                let step = SessionStep(
                    order: stepRecord.order, kind: stepRecord.kind,
                    plannedMinutes: stepRecord.plannedMinutes)
                step.id = stepRecord.id
                step.startedAt = stepRecord.startedAt
                step.endedAt = stepRecord.endedAt
                step.session = session
                context.insert(step)
                for repRecord in stepRecord.reps {
                    let rep = RepRecord(
                        isClean: repRecord.isClean, isColdRun: repRecord.isColdRun,
                        tempoBPM: repRecord.tempoBPM,
                        playedAt: repRecord.playedAt)
                    rep.id = repRecord.id
                    rep.step = step
                    context.insert(rep)
                }
            }
            added += 1
        }
        return added
    }

    /// A person's songs, each placed once, and when they came into Can play:
    /// where the journal has placed one already, under the backup's record
    /// or its own, the later word on where it is stands
    /// (``SongProgress/takeLater(_:at:canPlaySince:)``), counted as
    /// restored, and dates it.
    private func restoreSongs(_ archive: JournalArchive, people: [UUID: Person]) throws -> Int {
        var added = 0
        let cameIntoCanPlay = Dictionary(
            archive.canPlayEntries.map {
                (PersonSong(personID: $0.personID, songPath: $0.songPath), $0.enteredAt)
            },
            uniquingKeysWith: max)
        let progress = try context.fetch(FetchDescriptor<SongProgress>())
        let progressIDs = Set(progress.map(\.id))
        var placed = Dictionary(
            progress.compactMap { known in
                known.person.map { (PersonSong(personID: $0.id, songPath: known.songPath), known) }
            },
            uniquingKeysWith: { first, _ in first })
        let placedBefore = Set(placed.keys)
        for record in archive.songProgress {
            guard let person = record.personID.flatMap({ people[$0] }) else { continue }
            let song = PersonSong(personID: person.id, songPath: record.songPath)
            let status = SongProgress.Status(rawValue: record.status) ?? .wantToLearn
            if let known = placed[song] {
                let isLater = try take(
                    record, as: status, into: known, cameIntoCanPlay: cameIntoCanPlay[song])
                added += isLater ? 1 : 0
                continue
            }
            guard !progressIDs.contains(record.id) else { continue }
            let restored = SongProgress(
                person: person, songPath: record.songPath, status: status, at: record.changedAt)
            restored.id = record.id
            restored.canPlaySince = record.canPlaySince
            context.insert(restored)
            placed[song] = restored
            added += 1
        }
        added += try restoreCanPlayEntries(archive, besides: placedBefore)
        let playIDs = Set(try context.fetch(FetchDescriptor<PlayTime>()).map(\.id))
        for record in archive.playTimes where !playIDs.contains(record.id) {
            guard let person = record.personID.flatMap({ people[$0] }) else { continue }
            let play = PlayTime(
                person: person, songPath: record.songPath, startedAt: record.startedAt,
                seconds: record.seconds)
            play.id = record.id
            play.countsAsPractice = record.countsAsPractice
            context.insert(play)
            added += 1
        }
        return added
    }

    /// The records that name their person by ID.
    private func restoreSkills(_ archive: JournalArchive) throws -> Int {
        var added = 0
        func insert<T: PersistentModel, R>(
            _ records: [R], _ type: T.Type, id: (R) -> UUID, existing: (T) -> UUID, make: (R) -> T
        ) throws {
            let known = Set(try context.fetch(FetchDescriptor<T>()).map(existing))
            for record in records where !known.contains(id(record)) {
                context.insert(make(record))
                added += 1
            }
        }
        try insert(archive.scales, ScaleProgress.self, id: \.id, existing: \.id) { record in
            let scale = ScaleProgress(personID: record.personID, scaleID: record.scaleID)
            scale.id = record.id
            scale.partsPassed = record.partsPassed
            scale.passedAt = record.passedAt
            scale.reviewedAt = record.reviewedAt
            return scale
        }
        try insert(archive.drills, ChangeDrill.self, id: \.id, existing: \.id) { record in
            let drill = ChangeDrill(
                personID: record.personID, songPath: record.songPath, change: record.change,
                count: record.count,
                at: record.at)
            drill.id = record.id
            return drill
        }
        try insert(archive.lessons, LessonDay.self, id: \.id, existing: \.id) { record in
            let lesson = LessonDay(personID: record.personID, day: record.day)
            lesson.id = record.id
            lesson.feelingValue = record.feeling
            lesson.note = record.note
            return lesson
        }
        return added + (try restoreRecords(archive))
    }

    /// Help taken, song ratings, step times and flash cards, then the
    /// Daily Quiz.
    private func restoreRecords(_ archive: JournalArchive) throws -> Int {
        var added = 0
        func insert<T: PersistentModel, R>(
            _ records: [R], _ type: T.Type, id: (R) -> UUID, existing: (T) -> UUID, make: (R) -> T
        ) throws {
            let known = Set(try context.fetch(FetchDescriptor<T>()).map(existing))
            for record in records where !known.contains(id(record)) {
                context.insert(make(record))
                added += 1
            }
        }
        try insert(archive.help, HelpTaken.self, id: \.id, existing: \.id) { record in
            let help = HelpTaken(
                personID: record.personID, sessionID: record.sessionID,
                suggestion: record.suggestion, at: record.at)
            help.id = record.id
            return help
        }
        try insert(archive.helpShown, HelpShown.self, id: \.id, existing: \.id) { record in
            let shown = HelpShown(
                personID: record.personID, sessionID: record.sessionID, reason: record.reason,
                at: record.at)
            shown.id = record.id
            return shown
        }
        try insert(archive.songRatings, SongRating.self, id: \.id, existing: \.id) { record in
            let rating = SongRating(
                personID: record.personID, sessionID: record.sessionID, songPath: record.songPath,
                feeling: .aboutRight)
            // As saved, even a word this version doesn't read.
            rating.feelingValue = record.feeling
            rating.id = record.id
            return rating
        }
        try insert(archive.stepTimes, StepTime.self, id: \.id, existing: \.id) { record in
            let time = StepTime(
                personID: record.personID, sessionID: record.sessionID, order: record.order,
                kind: record.kind,
                plannedSeconds: record.plannedSeconds, actualSeconds: record.actualSeconds)
            time.id = record.id
            return time
        }
        try insert(archive.cards, CardReview.self, id: \.id, existing: \.id) { record in
            let card = CardReview(
                personID: record.personID, cardID: record.cardID, box: record.box,
                at: record.reviewedAt,
                wasRight: record.wasRight)
            card.id = record.id
            card.reviews = record.reviews
            return card
        }
        return added + (try restoreQuizzes(archive))
    }

    /// The Daily Quiz's days and answers, and setlists.
    private func restoreQuizzes(_ archive: JournalArchive) throws -> Int {
        var added = 0
        func insert<T: PersistentModel, R>(
            _ records: [R], _ type: T.Type, id: (R) -> UUID, existing: (T) -> UUID, make: (R) -> T
        ) throws {
            let known = Set(try context.fetch(FetchDescriptor<T>()).map(existing))
            for record in records where !known.contains(id(record)) {
                context.insert(make(record))
                added += 1
            }
        }
        try insert(archive.quizDays, QuizDay.self, id: \.id, existing: \.id) { record in
            let quiz = QuizDay(
                personID: record.personID, day: record.day, startedAt: record.startedAt)
            quiz.id = record.id
            quiz.endedAt = record.endedAt
            quiz.endedEarly = record.endedEarly
            return quiz
        }
        try insert(archive.quizAnswers, QuizAnswer.self, id: \.id, existing: \.id) { record in
            let answer = QuizAnswer(
                personID: record.personID, day: record.day, order: record.order,
                questionID: record.questionID, topic: record.topic, rank: record.rank,
                outcome: record.outcome, choice: record.choice, seconds: record.seconds)
            answer.id = record.id
            return answer
        }
        try insert(archive.setlists, Setlist.self, id: \.id, existing: \.id) { record in
            let setlist = Setlist(
                personID: record.personID, name: record.name, at: record.createdAt)
            setlist.id = record.id
            setlist.songPaths = record.songPaths
            return setlist
        }
        // One choice per person, keyed by the person: a choice already made
        // here stands (a backup never turns lookups back on), and of a
        // backup's own, only each person's newest is taken.
        let newest = Dictionary(
            archive.onlineLookups.map { ($0.personID, $0) },
            uniquingKeysWith: { $0.chosenAt >= $1.chosenAt ? $0 : $1 })
        try insert(
            newest.values.sorted { $0.chosenAt < $1.chosenAt }, OnlineLookups.self,
            id: \.personID, existing: \.personID
        ) { record in
            let choice = OnlineLookups(
                personID: record.personID, coverArt: record.coverArt, lyrics: record.lyrics,
                at: record.chosenAt)
            choice.id = record.id
            return choice
        }
        return added + (try restoreEndings(archive))
    }

    /// How sessions ended, what their steps were, and the lessons done.
    private func restoreEndings(_ archive: JournalArchive) throws -> Int {
        var added = 0
        func insert<T: PersistentModel, R>(
            _ records: [R], _ type: T.Type, id: (R) -> UUID, existing: (T) -> UUID, make: (R) -> T
        ) throws {
            let known = Set(try context.fetch(FetchDescriptor<T>()).map(existing))
            for record in records where !known.contains(id(record)) {
                context.insert(make(record))
                added += 1
            }
        }
        try insert(archive.sessionEndings, SessionEnding.self, id: \.id, existing: \.id) { record in
            let ending = SessionEnding(
                sessionID: record.sessionID, personID: record.personID,
                reason: PracticeSession.Ending(rawValue: record.reason) ?? .finished, at: record.at)
            ending.id = record.id
            return ending
        }
        try insert(archive.stepDetails, StepDetail.self, id: \.id, existing: \.id) { record in
            let detail = StepDetail(
                sessionID: record.sessionID, personID: record.personID, order: record.order,
                title: record.title, item: record.item)
            detail.id = record.id
            return detail
        }
        let lessonsDone = archive.theoryLessonsDone
        try insert(lessonsDone, TheoryLessonDone.self, id: \.id, existing: \.id) { record in
            let done = TheoryLessonDone(
                personID: record.personID, lessonID: record.lessonID, at: record.doneAt)
            done.id = record.id
            return done
        }
        try insert(archive.cardAnswers, CardAnswer.self, id: \.id, existing: \.id) { record in
            let answer = CardAnswer(
                personID: record.personID, cardID: record.cardID, at: record.answeredAt,
                wasRight: record.wasRight)
            answer.id = record.id
            return answer
        }
        try insert(archive.gatePartPasses, GatePartPass.self, id: \.id, existing: \.id) { record in
            let pass = GatePartPass(
                personID: record.personID, scaleID: record.scaleID, part: record.part,
                at: record.passedAt)
            pass.id = record.id
            return pass
        }
        return added + (try restoreGuitarOffReps(archive)) + (try restoreCoveredReps(archive))
            + (try restoreLoopedReps(archive)) + (try restoreKeyShiftedReps(archive))
            + (try restoreRunThroughs(archive)) + (try restoreScaleColdRuns(archive))
    }

    /// The runs of passed scales from memory.
    private func restoreScaleColdRuns(_ archive: JournalArchive) throws -> Int {
        let known = Set(try context.fetch(FetchDescriptor<ScaleColdRun>()).map(\.id))
        let new = archive.scaleColdRuns.filter { !known.contains($0.id) }
        for record in new {
            let run = ScaleColdRun(
                personID: record.personID, scaleID: record.scaleID, at: record.playedAt,
                clean: record.isClean, relearnedPart: record.relearnedPart)
            run.id = record.id
            context.insert(run)
        }
        return new.count
    }

    /// The reps played with the guitar off.
    private func restoreGuitarOffReps(_ archive: JournalArchive) throws -> Int {
        let known = Set(try context.fetch(FetchDescriptor<GuitarOffRep>()).map(\.id))
        let new = archive.guitarOffReps.filter { !known.contains($0.id) }
        for record in new {
            let mark = GuitarOffRep(repID: record.repID, personID: record.personID)
            mark.id = record.id
            context.insert(mark)
        }
        return new.count
    }

    /// The loop each rep over one was played over.
    private func restoreLoopedReps(_ archive: JournalArchive) throws -> Int {
        let known = Set(try context.fetch(FetchDescriptor<LoopedRep>()).map(\.id))
        let new = archive.loopedReps.filter { !known.contains($0.id) }
        for record in new {
            let looped = LoopedRep(
                repID: record.repID, personID: record.personID,
                loop: RepLoop(
                    seconds: record.startSeconds...max(record.endSeconds, record.startSeconds),
                    leeway: record.leewaySeconds))
            looped.id = record.id
            context.insert(looped)
        }
        return new.count
    }

    /// How far Key moved the song for each rep played with it moved.
    private func restoreKeyShiftedReps(_ archive: JournalArchive) throws -> Int {
        let known = Set(try context.fetch(FetchDescriptor<KeyShiftedRep>()).map(\.id))
        let new = archive.keyShiftedReps.filter { !known.contains($0.id) }
        for record in new {
            let shifted = KeyShiftedRep(
                repID: record.repID, personID: record.personID, semitones: record.semitones)
            shifted.id = record.id
            context.insert(shifted)
        }
        return new.count
    }

    /// Reviews' runs through their songs.
    private func restoreRunThroughs(_ archive: JournalArchive) throws -> Int {
        let known = Set(try context.fetch(FetchDescriptor<KeptRunThrough>()).map(\.id))
        let new = archive.runThroughs.filter { !known.contains($0.id) }
        for record in new {
            let run = KeptRunThrough(
                repID: record.repID, personID: record.personID, item: record.item,
                playedAt: record.playedAt, rating: record.rating)
            run.id = record.id
            run.onceMoreRepIDs = record.onceMoreRepIDs
            context.insert(run)
        }
        return new.count
    }

    /// Takes `record`, a backup's place for a song the journal has placed
    /// as `known`, in `status`; returns whether it was the later word. Moved
    /// into Can play from outside it, it came when the backup says
    /// (`cameIntoCanPlay`), or, from a backup from before that was kept,
    /// with the move: a date here is from before it left. Moved within Can
    /// play, it keeps the date it came here, unless the backup has it
    /// coming back later.
    private func take(
        _ record: JournalArchive.SongProgressRecord, as status: SongProgress.Status,
        into known: SongProgress, cameIntoCanPlay: Date?
    ) throws -> Bool {
        let (couldPlay, lastChanged) = (known.status.canPlay, known.changedAt)
        let isLater = known.takeLater(
            status, at: record.changedAt, canPlaySince: record.canPlaySince)
        guard isLater, status.canPlay, let personID = known.person?.id else { return isLater }
        if couldPlay {
            try keepCanPlayDate(record.songPath, for: personID, from: lastChanged)
            if let cameIntoCanPlay {
                try noteCameBack(record.songPath, for: personID, at: cameIntoCanPlay)
            }
        } else {
            try noteCanPlay(
                record.songPath, for: personID, at: cameIntoCanPlay ?? record.changedAt)
        }
        return isLater
    }

    /// When songs came into Can play: one date a person's song, the latest
    /// the backup has. A song in `placedBefore`, placed here before the
    /// restore, keeps the date it has, which ``take(_:as:into:cameIntoCanPlay:)``
    /// settled where the backup's word was later; only one with none here
    /// takes the backup's.
    private func restoreCanPlayEntries(
        _ archive: JournalArchive, besides placedBefore: Set<PersonSong>
    ) throws -> Int {
        let entries = try context.fetch(FetchDescriptor<CanPlayEntry>())
        let known = Set(entries.map(\.id))
        var dated = Dictionary(
            entries.map { (PersonSong(personID: $0.personID, songPath: $0.songPath), $0) },
            uniquingKeysWith: { first, _ in first })
        var restored = 0
        for record in archive.canPlayEntries where !known.contains(record.id) {
            let song = PersonSong(personID: record.personID, songPath: record.songPath)
            if let entry = dated[song] {
                if !placedBefore.contains(song) {
                    entry.enteredAt = max(entry.enteredAt, record.enteredAt)
                }
                continue
            }
            let entry = CanPlayEntry(
                personID: record.personID, songPath: record.songPath, at: record.enteredAt)
            entry.id = record.id
            context.insert(entry)
            dated[song] = entry
            restored += 1
        }
        return restored
    }

    /// What each rep covered.
    private func restoreCoveredReps(_ archive: JournalArchive) throws -> Int {
        let known = Set(try context.fetch(FetchDescriptor<CoveredRep>()).map(\.id))
        let new = archive.coveredReps.filter { !known.contains($0.id) }
        for record in new {
            let coverage = RepCoverage(
                kind: record.kind, sectionID: record.sectionID, sectionName: record.sectionName)
            let covered = CoveredRep(
                repID: record.repID, personID: record.personID, coverage: coverage)
            covered.id = record.id
            context.insert(covered)
        }
        return new.count
    }
}
