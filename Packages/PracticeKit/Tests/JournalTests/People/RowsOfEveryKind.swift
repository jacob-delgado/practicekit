import Foundation
import Journal
import PracticeVocabulary
import Testing
import Theory

/// A row of every model a person owns, written through the journal's own
/// writes: what a removal deletes, and what an open reads.
@MainActor
enum RowsOfEveryKind {
    static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    static let song = SongID()
    /// The song's verse, which history names.
    private static let verse = SongSection(name: "Verse", start: 0, end: 30)

    /// One row of every model a person owns, for `person`, played at
    /// `date`.
    static func practice(
        in journal: Journal, for person: Person, at date: Date = monday
    ) throws {
        try practiceSession(in: journal, for: person, at: date)
        try journal.addGoal(.words("Verse by heart"), source: .person, for: person, on: date)
        try journal.recordPlay(of: song, for: person, from: date, seconds: 60)
        let quiz = try #require(try journal.startQuiz(for: person, at: date))
        try journal.record(
            QuizDay.Answer(
                order: 0, questionID: "q", topic: "fretboard", rank: 1, outcome: .right,
                choice: "G", seconds: 5),
            in: quiz)
        try journal.endQuiz(quiz, early: false, at: date + 60)
        try journal.recordChanges(20, of: "G-C", in: song, for: person, at: date)
        try journal.setLessonDay(true, on: date, for: person)
        try journal.review(card: "card", wasRight: true, box: 2, for: person, at: date)
        try journal.pass("one", of: "Am-1", allParts: ["one"], for: person, at: date)
        try journal.recordColdRun(of: "Am-1", clean: true, for: person, at: date + 86_400)
        let setlist = try journal.addSetlist(named: "Gig", for: person, at: date)
        try journal.setSongs([song], of: setlist)
        try journal.setStatus(.workingOn, of: song, for: person, at: date)
        try journal.markTheoryLessonDone("keys.notes", for: person, at: date)
        try receiveReplies(in: journal, for: person, at: date)
        var setup = SongSettings()
        setup.strips[.other] = StemSettings()
        try journal.setSongSettings(setup, of: song, for: person, at: date)
        try journal.setChordShapes(["G": "G-open"], of: song, for: person)
        try journal.setRig(.rigB, of: verse.id, ofSong: song, for: person)
        try journal.setTabPart(1, ofTab: UUID(), of: song, for: person)
        var rig = RigEdit(of: Rig.starters[1])
        rig.record(Rig(name: "Mine"))
        try journal.updateRig(in: .rigB, of: person, with: rig)
        try journal.assign(
            MIDITrigger(kind: .controlChange, channel: 1, number: 64), to: .playPause, for: person)
        try journal.updatePreferences(of: person, at: date) { $0.showsLooper = true }
        try journal.chooseSoundDevice(
            Person.ChosenSoundDevice(uid: "BuiltInSpeakerDevice", name: "Speakers", modelUID: nil),
            as: .output, of: person, at: date)
        try journal.keepSecondSitting(
            ofADayOf: 91, for: person, on: DayNumber(date, in: .current))
        try journal.addTake(
            TakeFacts(sourceStartStemFrame: 0, speed: 1, recordedAt: date), of: song,
            recordedBy: person)
    }

    /// A session of a step on the song's verse, a review step and a
    /// scale step, each with what it works on, the first two with a rep,
    /// the review's rated, and help shown and taken.
    private static func practiceSession(
        in journal: Journal, for person: Person, at date: Date
    ) throws {
        try journal.setSections(SongSections([verse]), of: song)
        try journal.setProgression([Chord(root: PitchClass(7), quality: .major)], of: song)
        try journal.keepFoundChords(
            [ChordTimeline.Change(time: 0, chord: Chord(root: PitchClass(7), quality: .major))],
            of: song, at: date)
        try journal.keepLyrics(SongLyrics(lines: [.init(time: 0, text: "First line")]), of: song)
        let session = try journal.startSession(
            for: person, song: song,
            steps: [
                SessionStep.Plan(
                    step: .song, minutes: 10, item: .section(id: verse.id)),
                SessionStep.Plan(step: .review, minutes: 5, item: .song(song)),
                SessionStep.Plan(step: .scale, minutes: 5, item: .scale(id: "Am-1")),
            ],
            at: date)
        let steps = session.orderedSteps
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 90),
            covering: .section(id: verse.id, name: verse.name), in: steps[0], at: date)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 90), in: steps[1], at: date + 300)
        try journal.keepRunThrough(
            ReviewRun.Rating(kind: .review, ending: .clean), ofRunAt: date + 300, in: steps[1])
        try journal.recordHelpShown(.stuck, in: session, at: date + 60)
        try journal.recordHelpTaken(.slowDownBy, slowDownShare: 0.05, in: session, at: date + 61)
        try journal.finish(session, at: date + 600, pausedSeconds: 0)
    }

    /// A comment and a suggestion of a reviewer's reply, and an item one
    /// took back.
    private static func receiveReplies(
        in journal: Journal, for person: Person, at date: Date
    ) throws {
        try journal.receive(
            ReportComment.Incoming(
                replyItemID: UUID(), author: "Ms. Lee", text: "Nice",
                subject: .day(DayNumber(date, in: .current))),
            for: person, sentAt: date)
        try journal.receive(
            ReportSuggestion.Incoming(
                replyItemID: UUID(), author: "Ms. Lee", proposal: .status(.ableToPlay, of: song)),
            for: person, sentAt: date)
        try journal.takeBack(UUID(), sentAt: date, for: person)
    }
}
