import Foundation
import Journal
import Practice
import PracticeVocabulary
import Theory

/// A practice report or a reply to one (docs/design.md, *Report file*): a
/// `.practicekit` folder package holding `report.json` and `recordings/`.
/// A report carries a person's practice over some days; songs go by their
/// identity in the person's library and their name, never their audio,
/// though the person's own takes can go along in `recordings/`. A reply carries a reviewer's comments, suggested
/// goals and progress marks, pointing at the report's records by identity.
public struct PracticeReport: Codable, Equatable, Sendable {
    /// Report or reply.
    public enum Kind: String, Codable, Sendable {
        case report, reply
    }

    /// One session as shared.
    public struct Session: Codable, Equatable, Sendable, Identifiable {
        /// The session's identity in the person's journal.
        public let id: UUID
        /// When it started.
        public let startedAt: Date
        /// When it ended: as it was finished or stopped, or, for one the
        /// app didn't end, the last moment it showed activity. The takes
        /// of its song recorded from its start to its end are heard under
        /// it.
        public let endedAt: Date
        /// The day it counts for, the day it began where it began, at its
        /// start in the report's calendar.
        public let day: Date
        /// Minutes planned and practiced (pauses left out).
        public let plannedMinutes: Int, practicedMinutes: Int
        /// The seconds practiced, pauses left out, which add up where
        /// rounded minutes would not.
        public var practicedSeconds: Double
        /// The song, if it had one.
        public let song: Song?
        /// Its steps.
        public let steps: [Step]
        /// How it felt, as written: kept as text, so a report from a newer
        /// version, rated a way this one has no name for, still opens.
        fileprivate let savedFeeling: String?
        /// The person's note (empty if left out).
        public let note: String
        /// How it ended, as written: kept as text, so a report from a
        /// newer version, its session ended a way this one has no name
        /// for, still opens.
        fileprivate var savedEnding: String
        /// The song's tempo at full speed, in BPM; nil with no song, or a
        /// tempo not known.
        public var fullSpeedBPM: Int?
        /// Each time the coach offered help, and what was tried, in order.
        public var help: [HelpEpisode]
        /// The fastest tempo it held for the report's clean runs in a row
        /// of the whole song, as Progress charts it: a run at its slowest
        /// rep's tempo, a section's or a loop's aside. Nil when it held
        /// none.
        public var heldBPM: Int?
        /// Its song's sections, in song order, which a reviewer's goal can
        /// be on; nil with no song or none.
        public var sections: [Part]?

        /// The steps worth telling a reader about: each that worked on
        /// something ("F major, position 3") or came to something. A step
        /// with neither, a rest or a tuning, says nothing.
        public var namedSteps: [Step] {
            steps.filter { $0.title != nil || $0.tally.line != nil }
        }

        /// How it felt; nil when not rated, or rated a way this version
        /// has no name for.
        public var feeling: PracticeSession.Feeling? {
            savedFeeling.flatMap(PracticeSession.Feeling.init(rawValue:))
        }

        /// How it ended; nil for an ending this version has no name for.
        public var ending: PracticeSession.Ending? {
            PracticeSession.Ending(rawValue: savedEnding)
        }

        private enum CodingKeys: String, CodingKey {
            case id, startedAt, endedAt, day, plannedMinutes, practicedMinutes,
                practicedSeconds, song, steps
            case note, fullSpeedBPM, help, heldBPM, sections
            case savedFeeling = "feeling"
            case savedEnding = "ending"
        }
    }

    /// One step of a shared session.
    public struct Step: Codable, Equatable, Sendable {
        /// What it was, minutes planned, and its clean and missed reps.
        public let kind: String, plannedMinutes: Int, clean: Int, missed: Int
        /// What it worked on ("F major, position 3"); nil when its kind says
        /// it all.
        public var title: String?
        /// The slowest and fastest tempo of its clean reps; nil when none
        /// had a tempo.
        public var cleanTempos: ClosedRange<Int>?
        /// The minutes of chord changes timed in it.
        public var changes: [StepTally.Changes]
        /// Every rep, the cold run included, in the order played.
        public var reps: [Rep]
        /// Its reps over something besides its own stretch of the song: a
        /// section, a loop, or the whole song in a step on one part.
        public var passages: [StepTally.Passage]
        /// For a step on its session's song, the tempo the song was last
        /// held at for clean runs in a row before the session: a cold run
        /// slower than it says so. Nil for any other step, and before the
        /// song was held.
        public var lastHeldBPM: Int?
        /// A review's run through, its first rep, said on its own: nil for
        /// any other step.
        public var runThrough: StepTally.RunThrough?

        /// Its reps, their tempos, what else they were over and its chord
        /// changes, to say in a line.
        public var tally: StepTally {
            StepTally(
                clean: clean, missed: missed, cleanTempos: cleanTempos, changes: changes,
                runThrough: runThrough, passages: passages)
        }
    }

    /// One rep of a step, as shared.
    public struct Rep: Codable, Equatable, Sendable {
        /// Whether it was clean, and whether it was the cold run.
        public let isClean: Bool, isColdRun: Bool
        /// The tempo it was played at, if known.
        public let tempoBPM: Int?
        /// What a warm rep was over besides the step's own stretch of the
        /// song (a section, a loop, or the whole song in a step on one
        /// part), said in the step's passages instead; nil for one over the
        /// step's own.
        public let over: StepTally.Over?
        /// How far Key moved the song from its recorded key; nil for one
        /// played as recorded.
        public let keyShift: KeyShift?
        /// A run that was more than a rep of its step.
        public enum Run: String, Codable, Equatable, Sendable {
            /// A review's run once more, as its run through was played,
            /// after the part it slipped in held: said with the run through.
            case onceMore
        }

        /// What more it was than a rep; nil for a rep.
        public let run: Run?

        /// A rep, clean or not, cold or not, at `tempoBPM`, over `over`
        /// besides the step's own stretch, if anything, with the song moved
        /// `keyShift`, if it was, and more than a rep as `run` says.
        public init(
            isClean: Bool, isColdRun: Bool, tempoBPM: Int?, over: StepTally.Over? = nil,
            keyShift: KeyShift? = nil, run: Run? = nil
        ) {
            self.isClean = isClean
            self.isColdRun = isColdRun
            self.tempoBPM = tempoBPM
            self.over = over
            self.keyShift = keyShift
            self.run = run
        }

        /// Whether it counts as the step's own: not over a passage, nor a
        /// review's run once more.
        var isOwn: Bool { over == nil && run != .onceMore }
    }

    /// A lesson day in the report.
    public struct Lesson: Codable, Equatable, Sendable {
        /// The day.
        public let day: Date
        /// How the lesson felt, as written: kept as text, so a report from
        /// a newer version, rated a way this one has no name for, still
        /// opens.
        fileprivate let savedFeeling: String?

        /// How the lesson felt; nil when not rated, or rated a way this
        /// version has no name for.
        public var feeling: PracticeSession.Feeling? {
            savedFeeling.flatMap(PracticeSession.Feeling.init(rawValue:))
        }

        private enum CodingKeys: String, CodingKey {
            case day
            case savedFeeling = "feeling"
        }
    }

    /// A song's status in the report, or one a reply suggests.
    public struct SongStatus: Codable, Equatable, Sendable, Identifiable {
        /// The mark's identity, for a reply.
        public let id: UUID
        /// The song.
        public let song: Song
        /// Its status.
        public let status: String

        /// `song` at `status`.
        public init(id: UUID = UUID(), song: Song, status: String) {
            self.id = id
            self.song = song
            self.status = status
        }
    }

    /// A reviewer's comment, on a session, on a day, or on all the
    /// report's days.
    public struct Comment: Codable, Equatable, Sendable, Identifiable {
        /// Its identity, so importing it twice keeps one.
        public let id: UUID
        /// The session it is about, or the day; neither for all the
        /// report's days.
        public let sessionID: UUID?, day: Date?
        /// What it says.
        public let text: String

        /// A comment on `sessionID`, on `day`, or with neither, on all the
        /// report's days.
        public init(id: UUID = UUID(), sessionID: UUID?, day: Date?, text: String) {
            self.id = id
            self.sessionID = sessionID
            self.day = day
            self.text = text
        }

        /// Whether it is on all the report's days, not one session or day.
        public var isOnAllTheDays: Bool { sessionID == nil && day == nil }
    }

    /// A goal a reviewer suggests: in words, or a number to reach, as
    /// Today's goals are.
    public struct SuggestedGoal: Codable, Equatable, Sendable, Identifiable {
        /// What a goal with a number reaches, on a song, or one `part` of
        /// it.
        public enum Target: Codable, Equatable, Sendable {
            /// The method's clean runs in a row of `song`, or its `part`, at
            /// `bpm` or faster.
            case tempo(song: Song, bpm: Int, part: Part? = nil)
            /// `count` clean runs in a row of `song`, or its `part`.
            case cleanStreak(song: Song, count: Int, part: Part? = nil)
            /// Minutes of practice that day.
            case minutes(Int)
        }

        /// Its identity.
        public let id: UUID
        /// The day it is for, and what it is.
        public let day: Date, text: String
        /// The number it reaches; nil for a goal in words.
        public var target: Target?

        /// `text` as a goal for `day`.
        public init(id: UUID = UUID(), day: Date, text: String) {
            self.id = id
            self.day = day
            self.text = text
        }

        /// A goal for `day` to reach `target`, said as Today says it, with
        /// `cleanInARow` the clean runs a tempo is held for, and its song
        /// called as `name` calls it, as the review does
        /// (``PracticeReport/name(of:)``): "Basket Case: 5 clean in a row at
        /// 90 BPM", "Basket Case by Sam: 10 clean in a row", "20 minutes of
        /// practice".
        public init(
            id: UUID = UUID(), day: Date, target: Target, cleanInARow: Int,
            naming name: (Song) -> String
        ) {
            let on = [target.song.map(name), target.part?.name].compactMap { $0 }
                .joined(separator: ", ")
            let text =
                switch target {
                case .tempo(_, let bpm, _): "\(on): \(cleanInARow) clean in a row at \(bpm) BPM"
                case .cleanStreak(_, let count, _): "\(on): \(count) clean in a row"
                case .minutes(let minutes): "\(minutes) minutes of practice"
                }
            self.init(id: id, day: day, text: text)
            self.target = target
        }
    }

    /// This format's version; raised when a field changes meaning or
    /// becomes required. A file another version made is refused as it is
    /// read (``read(from:)``), saying what to do next (``OtherVersion``).
    public static let currentVersion = 3
    /// The package's extension.
    public static let fileExtension = "practicekit"

    /// The format's version.
    public var version = currentVersion
    /// Report or reply.
    public var kind: Kind
    /// The report's identity; a reply has its report's.
    public var id: UUID
    /// The person the report is about.
    public var personID: UUID, personName: String
    /// The days it covers: from its start to where its last day ends, now
    /// or as the next day begins.
    public var from: Date, to: Date
    /// When it was made.
    public var createdAt: Date
    /// The day the person's practice history began, at its start where
    /// they live: no day before it holds their practice.
    public var historyBeganOn: Date
    /// The person's time zone, by its identifier, which names the days
    /// they practiced on, `historyBeganOn` among them.
    public var timeZone: String
    /// The report's sessions, lesson days and song statuses.
    public var sessions: [Session] = [], lessons: [Lesson] = [], songs: [SongStatus] = []
    /// The clean runs in a row a tempo is held for, as the person
    /// practices; the method's, for a report that says a number no
    /// practice could count by.
    public var cleanInARow: Int {
        get {
            (1...Self.mostInARow).contains(savedCleanInARow)
                ? savedCleanInARow : PracticeRules().cleanToPass
        }
        set { savedCleanInARow = newValue }
    }
    /// The most clean runs in a row a report can count by: Settings offers
    /// far fewer, and a report from another Mac can say anything.
    private static let mostInARow = 100
    private var savedCleanInARow = PracticeRules().cleanToPass
    /// A reply's reviewer.
    public var reviewer = ""
    /// A reply's comments.
    public var comments: [Comment] = []
    /// A reply's suggested goals.
    public var suggestedGoals: [SuggestedGoal] = []
    /// A reply's progress marks: new statuses for songs.
    public var marks: [SongStatus] = []
    /// A reply's comments, goals and marks taken out since an earlier
    /// send, by identity, for that send to be taken back.
    public var takenBack: [UUID] = []
    /// The person's takes that go along, their files in `recordings/`.
    public var recordings: [Recording] = []

    private enum CodingKeys: String, CodingKey {
        case version, kind, id, personID, personName, from, to, createdAt, historyBeganOn
        case timeZone
        case sessions, lessons, songs, reviewer, comments, suggestedGoals, marks
        case recordings, takenBack
        case savedCleanInARow = "cleanInARow"
    }

    /// A report on `person` for the days that begin within `interval`,
    /// each session on the day it counts for, naming each song by its
    /// identity and the title the journal keeps, in the library or gone
    /// from it. Notes are left out on the days in `privateDays` (start of
    /// day), and each song's full speed and confirmed sections are the
    /// journal's.
    @MainActor
    public static func make(
        from journal: Journal, for person: Person, in interval: DateInterval,
        privateDays: Set<Date> = [],
        cleanInARow: Int = PracticeRules().cleanToPass, calendar: Calendar = .current,
        at date: Date = .now
    ) throws -> PracticeReport {
        var report = PracticeReport(
            kind: .report, id: UUID(), personID: person.id, personName: person.name,
            from: interval.start,
            to: interval.end, createdAt: date,
            historyBeganOn: calendar.startOfDay(for: person.createdAt),
            timeZone: calendar.timeZone.identifier)
        report.cleanInARow = cleanInARow
        let songsKept = try SongLookup(journal)
        report.sessions = try Sharing(
            journal: journal, songsKept: songsKept, privateDays: privateDays,
            cleanInARow: cleanInARow, calendar: calendar
        ).sessions(of: person, in: interval)
        report.historyBeganOn = historyBegan(
            for: person, sessionDays: report.sessions.map(\.day), in: calendar)
        report.lessons = try lessons(of: person, in: interval, from: journal, calendar: calendar)
        report.songs = try journal.statuses(for: person).map { id, status in
            SongStatus(id: UUID(), song: songsKept[id], status: status.rawValue)
        }
        .sorted { $0.song.precedes($1.song) }
        return report
    }
}

extension PracticeReport {
    /// What a report shares its sessions by: the journal they're read
    /// from, its songs as named, the days whose notes stay private, the
    /// clean runs in a row a tempo is held for, and the person's calendar.
    private struct Sharing {
        let journal: Journal
        let songsKept: SongLookup
        let privateDays: Set<Date>
        let cleanInARow: Int
        let calendar: Calendar

        /// `person`'s finished sessions on the days that begin within
        /// `interval`, as shared: each song named as `songsKept` names it,
        /// with its full speed, its confirmed sections and the tempo it
        /// was held at, and no note on the days in `privateDays`.
        @MainActor
        func sessions(of person: Person, in interval: DateInterval) throws -> [Session] {
            let sessions = try journal.sessions(
                for: person, onDaysIn: interval, calendar: calendar)
            let songs = Set(sessions.compactMap(\.songID))
            let tempos = try journal.songs(withIDs: songs).mapValues(\.tempo)
            let sections = try journal.sections(ofSongs: songs).mapValues {
                $0.all.filter(\.isConfirmed).map { Part(id: $0.id, name: $0.name) }
            }
            let lastHeld = try journal.lastHeldTempos(
                for: person, onDaysIn: interval, calendar: calendar)
            return try sessions.compactMap { session in
                // The read is of finished sessions: one that runs isn't
                // shared.
                guard case .ended(let ending, let endedAt) = session.state else { return nil }
                let day = session.day.start(in: calendar)
                return Session(
                    id: session.id, startedAt: session.startedAt, endedAt: endedAt, day: day,
                    plannedMinutes: session.plannedMinutes,
                    practicedMinutes: Int(((session.practicedSeconds ?? 0) / 60).rounded()),
                    practicedSeconds: session.practicedSeconds ?? 0,
                    song: session.songID.map { songsKept[$0] },
                    steps: try session.orderedSteps.map { step in
                        var shared = try Step(step, names: songsKept.names, in: journal)
                        if step.playsTheSessionsSong { shared.lastHeldBPM = lastHeld[session.id] }
                        return shared
                    },
                    savedFeeling: session.feeling?.rawValue,
                    note: privateDays.contains(day) ? "" : session.note,
                    savedEnding: ending.rawValue,
                    fullSpeedBPM: session.songID.flatMap { tempos[$0]?.fullSpeedBPM },
                    help: try journal.help(in: session),
                    heldBPM: heldBPM(of: session),
                    sections: session.songID.flatMap { sections[$0] })
            }
        }

        /// The fastest tempo `session` held its song at for clean runs in
        /// a row; nil with no song or none held.
        @MainActor
        private func heldBPM(of session: PracticeSession) -> Int? {
            session.songID.flatMap { song in
                journal.heldTempoLines(of: [session], inARow: cleanInARow, calendar: calendar)
                    .songs[song]?.map(\.bpm).max()
            }
        }
    }

    /// `person`'s lesson days in `interval`, oldest first, with how each
    /// felt.
    @MainActor
    private static func lessons(
        of person: Person, in interval: DateInterval, from journal: Journal, calendar: Calendar
    ) throws -> [Lesson] {
        try journal.lessons(for: person, in: interval, calendar: calendar).map {
            Lesson(day: $0.day.start(in: calendar), savedFeeling: $0.feeling?.rawValue)
        }
    }

    /// The calendar its days are named by: the person's, in their time
    /// zone, so a reviewer elsewhere reads the days they practiced on;
    /// the reader's own for a zone this Mac has no name for.
    public var calendar: Calendar {
        var calendar = Calendar.current
        if let zone = TimeZone(identifier: timeZone) { calendar.timeZone = zone }
        return calendar
    }

    /// When the person's practice history began, said where the days it
    /// covers start before it: "Sam's practice history began on Dec 3,
    /// 2026, so the days before it show no practice."; nil otherwise.
    public var historyStartSaid: String? {
        Self.historyBegan(on: historyBeganOn, after: from, in: calendar).map {
            "\(personName)'s practice history began on \($0), so the days before it show no "
                + "practice."
        }
    }

    /// The day `person`'s practice history began, at its start in
    /// `calendar`: the day they were added, or the first of `sessionDays`
    /// if that comes first, as a session's day is the day it began where
    /// it began, which, in a time zone behind this one, can be the day
    /// before.
    static func historyBegan(
        for person: Person, sessionDays: [Date], in calendar: Calendar
    ) -> Date {
        let added = calendar.startOfDay(for: person.createdAt)
        return min(added, sessionDays.min() ?? added)
    }

    /// The day `began`, "Dec 3, 2026", where it comes after the day
    /// `first` begins in `calendar`: the day a practice history began,
    /// said only where days before it are shown.
    static func historyBegan(
        on began: Date, after first: Date, in calendar: Calendar
    )
        -> String?
    {
        guard began > calendar.startOfDay(for: first) else { return nil }
        return began.formatted(
            Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: calendar.timeZone))
    }

    /// A moment in the last day it covers, to name that day by: `to` can
    /// be the start of the day after.
    public var lastDay: Date { max(from, to.addingTimeInterval(-1)) }

    /// An empty reply to this report, by `reviewer`.
    public func reply(by reviewer: String, at date: Date = .now) -> PracticeReport {
        var reply = PracticeReport(
            kind: .reply, id: id, personID: personID, personName: personName, from: from, to: to,
            createdAt: date, historyBeganOn: historyBeganOn, timeZone: timeZone)
        reply.reviewer = reviewer
        return reply
    }
}

extension PracticeReport.Step {
    /// `step` as shared, its song named as `names` name it: what it
    /// worked on, its tally, and every rep with what else it was over and
    /// how far Key moved the song, from `journal`.
    @MainActor
    init(_ step: SessionStep, names: SongNames, in journal: Journal) throws {
        let song = step.song.map { names[$0] }
        let title = step.step.detail(song: song, section: step.part?.name, itemID: step.itemID)
        let tally = try journal.tally(of: step)
        let passageOf = journal.passageOfEachRep(in: step)
        self.init(
            kind: step.kind.rawValue, plannedMinutes: step.plannedMinutes, clean: tally.clean,
            missed: tally.missed, title: title, cleanTempos: tally.cleanTempos,
            changes: tally.changes,
            reps: step.orderedReps.map {
                PracticeReport.Rep(
                    isClean: $0.isClean, isColdRun: $0.isColdRun, tempoBPM: $0.tempoBPM,
                    over: passageOf[$0.id],
                    keyShift: $0.keyShiftSemitones == 0
                        ? nil : KeyShift(semitones: $0.keyShiftSemitones),
                    run: $0.isOnceMore ? .onceMore : nil)
            }, passages: tally.passages, runThrough: tally.runThrough)
    }
}

extension PracticeReport {
    /// One take of the person playing along, shared with the report.
    public struct Recording: Codable, Equatable, Sendable, Identifiable {
        /// The take's identity, which also names its file, so a report from
        /// anywhere can never point outside its own package.
        public let id: UUID
        /// The song it was played along with.
        public let song: Song
        /// When it was recorded.
        public let recordedAt: Date
        /// The song's speed while recording; 1 is as recorded.
        public let speed: Double
        /// The Key the song played in while recording; nil as recorded.
        public let keyShift: KeyShift?

        /// A recording of `song` from `recordedAt`, played at `speed` in
        /// `keyShift` (nil or none as recorded).
        public init(
            id: UUID = UUID(), song: Song, recordedAt: Date, speed: Double,
            keyShift: KeyShift? = nil
        ) {
            self.id = id
            self.song = song
            self.recordedAt = recordedAt
            self.speed = speed
            self.keyShift = keyShift == KeyShift.none ? nil : keyShift
        }

        /// How the song played as it was recorded, after the take's name:
        /// " at 75%, with Key a whole step up"; empty at full speed in the
        /// song's own key. A teacher marking it hears why it sits lower or
        /// higher than the song.
        public var asPlayed: String {
            (speed == 1 ? "" : " at " + speed.formatted(.percent.precision(.fractionLength(0))))
                + (keyShift?.said.map { ", with Key \($0)" } ?? "")
        }
    }
}
