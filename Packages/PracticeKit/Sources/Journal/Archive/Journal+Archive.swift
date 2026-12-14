import Foundation
import SwiftData

extension Journal {
    /// Everything in the journal, as plain values.
    public func archive() throws -> JournalArchive {
        func all<T: PersistentModel>(_ type: T.Type) throws -> [T] {
            try context.fetch(FetchDescriptor<T>())
        }
        var archive = JournalArchive()
        archive.people = try all(Person.self).map {
            .init(
                id: $0.id, name: $0.name, role: $0.roleValue, color: $0.color,
                createdAt: $0.createdAt)
        }
        archive.sessions = try all(PracticeSession.self).map { session in
            .init(
                id: session.id, personID: session.person?.id,
                plannedMinutes: session.plannedMinutes,
                songPath: session.songPath, startedAt: session.startedAt, endedAt: session.endedAt,
                pausedSeconds: session.pausedSeconds, feeling: session.feelingValue,
                note: session.note,
                steps: session.orderedSteps.map { step in
                    .init(
                        id: step.id, order: step.order, kind: step.kind,
                        plannedMinutes: step.plannedMinutes,
                        startedAt: step.startedAt, endedAt: step.endedAt,
                        reps: step.orderedReps.map {
                            .init(
                                id: $0.id, isClean: $0.isClean, isColdRun: $0.isColdRun,
                                tempoBPM: $0.tempoBPM,
                                playedAt: $0.playedAt)
                        })
                })
        }
        try archiveRest(into: &archive)
        return archive
    }

    /// Goals, songs and the records that name their person by ID.
    private func archiveRest(into archive: inout JournalArchive) throws {
        func all<T: PersistentModel>(_ type: T.Type) throws -> [T] {
            try context.fetch(FetchDescriptor<T>())
        }
        let targets = try all(GoalTarget.self).reduce(into: [UUID: Int]()) {
            $0[$1.goalID] = $1.value
        }
        let items = try all(GoalItem.self).reduce(into: [UUID: String]()) {
            $0[$1.goalID] = $1.key
        }
        let dueDays = try all(GoalDueDay.self).reduce(into: [UUID: Date]()) {
            $0[$1.goalID] = $1.day
        }
        archive.goals = try all(Goal.self).map {
            .init(
                id: $0.id, personID: $0.person?.id, day: $0.day, kind: $0.kindValue, text: $0.text,
                source: $0.sourceValue, isDone: $0.isDone, createdAt: $0.createdAt,
                target: targets[$0.id], item: items[$0.id], dueBy: dueDays[$0.id])
        }
        archive.songProgress = try all(SongProgress.self).map {
            .init(
                id: $0.id, personID: $0.person?.id, songPath: $0.songPath, status: $0.statusValue,
                canPlaySince: $0.canPlaySince, changedAt: $0.changedAt)
        }
        archive.playTimes = try all(PlayTime.self).map {
            .init(
                id: $0.id, personID: $0.person?.id, songPath: $0.songPath, startedAt: $0.startedAt,
                seconds: $0.seconds, countsAsPractice: $0.countsAsPractice)
        }
        try archiveSkills(into: &archive)
    }

    /// The records that name their person by ID.
    private func archiveSkills(into archive: inout JournalArchive) throws {
        func all<T: PersistentModel>(_ type: T.Type) throws -> [T] {
            try context.fetch(FetchDescriptor<T>())
        }
        archive.scales = try all(ScaleProgress.self).map {
            .init(
                id: $0.id, personID: $0.personID, scaleID: $0.scaleID, partsPassed: $0.partsPassed,
                passedAt: $0.passedAt, reviewedAt: $0.reviewedAt)
        }
        archive.drills = try all(ChangeDrill.self).map {
            .init(
                id: $0.id, personID: $0.personID, songPath: $0.songPath, change: $0.change,
                count: $0.count, at: $0.at)
        }
        archive.lessons = try all(LessonDay.self).map {
            .init(
                id: $0.id, personID: $0.personID, day: $0.day, feeling: $0.feelingValue,
                note: $0.note)
        }
        archive.help = try all(HelpTaken.self).map {
            .init(
                id: $0.id, personID: $0.personID, sessionID: $0.sessionID,
                suggestion: $0.suggestion, at: $0.at)
        }
        archive.helpShown = try all(HelpShown.self).map {
            .init(
                id: $0.id, personID: $0.personID, sessionID: $0.sessionID, reason: $0.reason,
                at: $0.at)
        }
        archive.songRatings = try all(SongRating.self).map {
            .init(
                id: $0.id, personID: $0.personID, sessionID: $0.sessionID, songPath: $0.songPath,
                feeling: $0.feelingValue)
        }
        archive.stepTimes = try all(StepTime.self).map {
            .init(
                id: $0.id, personID: $0.personID, sessionID: $0.sessionID, order: $0.order,
                kind: $0.kind,
                plannedSeconds: $0.plannedSeconds, actualSeconds: $0.actualSeconds)
        }
        archive.cards = try all(CardReview.self).map {
            .init(
                id: $0.id, personID: $0.personID, cardID: $0.cardID, box: $0.box,
                reviewedAt: $0.reviewedAt,
                wasRight: $0.wasRight, reviews: $0.reviews)
        }
        try archiveQuizzes(into: &archive)
    }

    /// The Daily Quiz's days and answers, and setlists.
    private func archiveQuizzes(into archive: inout JournalArchive) throws {
        func all<T: PersistentModel>(_ type: T.Type) throws -> [T] {
            try context.fetch(FetchDescriptor<T>())
        }
        archive.quizDays = try all(QuizDay.self).map {
            .init(
                id: $0.id, personID: $0.personID, day: $0.day, startedAt: $0.startedAt,
                endedAt: $0.endedAt, endedEarly: $0.endedEarly)
        }
        archive.quizAnswers = try all(QuizAnswer.self).map {
            .init(
                id: $0.id, personID: $0.personID, day: $0.day, order: $0.order,
                questionID: $0.questionID, topic: $0.topic, rank: $0.rank, outcome: $0.outcome,
                choice: $0.choice, seconds: $0.seconds)
        }
        archive.setlists = try all(Setlist.self).map {
            .init(
                id: $0.id, personID: $0.personID, name: $0.name, songPaths: $0.songPaths,
                createdAt: $0.createdAt)
        }
        archive.sessionEndings = try all(SessionEnding.self).map {
            .init(
                id: $0.id, sessionID: $0.sessionID, personID: $0.personID, reason: $0.reasonValue,
                at: $0.at)
        }
        archive.stepDetails = try all(StepDetail.self).map {
            .init(
                id: $0.id, sessionID: $0.sessionID, personID: $0.personID, order: $0.order,
                title: $0.title, item: $0.item)
        }
        archive.onlineLookups = try all(OnlineLookups.self).map {
            .init(
                id: $0.id, personID: $0.personID, coverArt: $0.coverArt, lyrics: $0.lyrics,
                chosenAt: $0.chosenAt)
        }
        archive.theoryLessonsDone = try all(TheoryLessonDone.self).map {
            .init(id: $0.id, personID: $0.personID, lessonID: $0.lessonID, doneAt: $0.doneAt)
        }
        archive.cardAnswers = try all(CardAnswer.self).map {
            .init(
                id: $0.id, personID: $0.personID, cardID: $0.cardID, answeredAt: $0.answeredAt,
                wasRight: $0.wasRight)
        }
        try archiveScaleMarks(into: &archive)
        try archiveRepMarks(into: &archive)
        try archiveReplies(into: &archive)
    }

    /// What is kept beside a scale's progress: when each part of its gate
    /// first passed, and its runs from memory.
    private func archiveScaleMarks(into archive: inout JournalArchive) throws {
        archive.gatePartPasses = try context.fetch(FetchDescriptor<GatePartPass>()).map {
            .init(
                id: $0.id, personID: $0.personID, scaleID: $0.scaleID, part: $0.part,
                passedAt: $0.passedAt)
        }
        archive.scaleColdRuns = try context.fetch(FetchDescriptor<ScaleColdRun>()).map {
            .init(
                id: $0.id, personID: $0.personID, scaleID: $0.scaleID, playedAt: $0.playedAt,
                isClean: $0.isClean, relearnedPart: $0.relearnedPart)
        }
    }

    /// What is kept beside a rep: the guitar off, what it covered, the
    /// loop, Key, and how a review's run ended.
    private func archiveRepMarks(into archive: inout JournalArchive) throws {
        archive.guitarOffReps = try context.fetch(FetchDescriptor<GuitarOffRep>()).map {
            .init(id: $0.id, repID: $0.repID, personID: $0.personID)
        }
        archive.coveredReps = try context.fetch(FetchDescriptor<CoveredRep>()).map {
            .init(
                id: $0.id, repID: $0.repID, personID: $0.personID, kind: $0.kind,
                sectionID: $0.sectionID, sectionName: $0.sectionName)
        }
        archive.loopedReps = try context.fetch(FetchDescriptor<LoopedRep>()).map {
            .init(
                id: $0.id, repID: $0.repID, personID: $0.personID, startSeconds: $0.startSeconds,
                endSeconds: $0.endSeconds, leewaySeconds: $0.leewaySeconds)
        }
        archive.keyShiftedReps = try context.fetch(FetchDescriptor<KeyShiftedRep>()).map {
            .init(id: $0.id, repID: $0.repID, personID: $0.personID, semitones: $0.semitones)
        }
        archive.runThroughs = try context.fetch(FetchDescriptor<KeptRunThrough>()).map {
            .init(
                id: $0.id, repID: $0.repID, personID: $0.personID, item: $0.item,
                playedAt: $0.playedAt, rating: $0.rating, onceMoreRepIDs: $0.onceMoreRepIDs)
        }
        archive.canPlayEntries = try context.fetch(FetchDescriptor<CanPlayEntry>()).map {
            .init(id: $0.id, personID: $0.personID, songPath: $0.songPath, enteredAt: $0.enteredAt)
        }
    }
}
