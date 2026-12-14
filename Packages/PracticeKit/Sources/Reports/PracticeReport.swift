import Foundation
import Journal
import Practice
import Theory

/// A practice report or a reply to one (docs/design.md, *Report file*): a
/// `.practicekit` folder package holding `report.json` and `recordings/`.
/// A report carries a person's practice over some days; songs go by name
/// only, never their audio, though the person's own takes can go along in
/// `recordings/`. A reply carries a reviewer's comments, suggested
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
        /// Minutes planned and practiced (pauses left out).
        public let plannedMinutes: Int, practicedMinutes: Int
        /// The seconds practiced, pauses left out, which add up where
        /// rounded minutes would not; nil in a report from before they were
        /// kept.
        public var practicedSeconds: Double?
        /// The song, by its name, if it had one.
        public let song: String?
        /// Its steps.
        public let steps: [Step]
        /// How it felt, and the person's note (empty if left out).
        public let feeling: String?, note: String
        /// How it ended, as written: kept as text, so a report from a
        /// newer version, its session ended a way this one has no name
        /// for, still opens.
        fileprivate var savedEnding: String?
        /// The song's tempo at full speed, in BPM; nil with no song, a
        /// tempo not known, or in a report from before it was kept.
        public var fullSpeedBPM: Int?
        /// Each time the coach offered help, and what was tried, in order;
        /// nil in a report from before it was kept.
        public var help: [HelpEpisode]?
        /// The fastest tempo it held for the report's clean runs in a row
        /// of the whole song, as Progress charts it: a run at its slowest
        /// rep's tempo, a section's or a loop's aside. Nil when it held
        /// none, and in a report from before it was kept.
        public var heldBPM: Int?
        /// Its song's sections, in song order, which a reviewer's goal can
        /// be on; nil with no song or none, and in a report from before
        /// they were kept.
        public var sections: [Part]?

        /// The steps worth telling a reader about: each that worked on
        /// something ("F major, position 3") or came to something. A step
        /// with neither, a rest or a tuning, says nothing.
        public var namedSteps: [Step] {
            steps.filter { $0.title != nil || $0.tally.line != nil }
        }

        /// How it ended; nil in a report from before endings were kept,
        /// or ended a way this version has no name for.
        public var ending: PracticeSession.Ending? {
            savedEnding.flatMap(PracticeSession.Ending.init(rawValue:))
        }

        private enum CodingKeys: String, CodingKey {
            case id, startedAt, plannedMinutes, practicedMinutes, practicedSeconds, song, steps
            case feeling, note, fullSpeedBPM, help, heldBPM, sections
            case savedEnding = "ending"
        }
    }

    /// One step of a shared session.
    public struct Step: Codable, Equatable, Sendable {
        /// What it was, minutes planned, and its clean and missed reps.
        public let kind: String, plannedMinutes: Int, clean: Int, missed: Int
        /// What it worked on ("F major, position 3"); nil when its kind says
        /// it all, or in a report from before titles were kept.
        public var title: String?
        /// The slowest and fastest tempo of its clean reps; nil when none
        /// had a tempo, or in a report from before tempos were kept.
        public var cleanTempos: ClosedRange<Int>?
        /// The minutes of chord changes timed in it; nil in a report from
        /// before they were kept.
        public var changes: [StepTally.Changes]?
        /// Every rep, the cold run included, in the order played; nil in a
        /// report from before they were kept.
        public var reps: [Rep]?
        /// Its reps over something besides its own stretch of the song: a
        /// section, a loop, or the whole song in a step on one part; nil
        /// in a report from before they were kept.
        public var passages: [StepTally.Passage]?
        /// For a step on its session's song, the tempo the song was last
        /// held at for clean runs in a row before the session: a cold run
        /// slower than it says so. Nil for any other step, before the song
        /// was held, and in a report from before it was kept.
        public var lastHeldBPM: Int?
        /// A review's run through, its first rep, said on its own: nil for
        /// any other step, and in a report from before it was kept.
        public var runThrough: StepTally.RunThrough?

        /// Its reps, their tempos, what else they were over and its chord
        /// changes, to say in a line.
        public var tally: StepTally {
            StepTally(
                clean: clean, missed: missed, cleanTempos: cleanTempos, changes: changes ?? [],
                runThrough: runThrough, passages: passages ?? [])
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
        /// step's own, and in a report from before it was kept.
        public let over: StepTally.Over?
        /// How far Key moved the song from its recorded key; nil for one
        /// played as recorded, and in a report from before it was kept.
        public let keyShift: KeyShift?
        /// A run that was more than a rep of its step.
        public enum Run: String, Codable, Equatable, Sendable {
            /// A review's run once more, as its run through was played,
            /// after the part it slipped in held: said with the run through.
            case onceMore
        }

        /// What more it was than a rep; nil for a rep, and in a report from
        /// before it was kept.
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
        /// The day, and how the lesson felt.
        public let day: Date, feeling: String?
    }

    /// A song's status in the report, or one a reply suggests.
    public struct SongStatus: Codable, Equatable, Sendable, Identifiable {
        /// The mark's identity, for a reply.
        public let id: UUID
        /// The song by name, and its status.
        public let song: String, status: String

        /// `song` at `status`.
        public init(id: UUID = UUID(), song: String, status: String) {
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
        /// What a goal with a number reaches, on a song by its name, or one
        /// `part` of it; a reply from before parts has none.
        public enum Target: Codable, Equatable, Sendable {
            /// The method's clean runs in a row of `song`, or its `part`, at
            /// `bpm` or faster.
            case tempo(song: String, bpm: Int, part: Part? = nil)
            /// `count` clean runs in a row of `song`, or its `part`.
            case cleanStreak(song: String, count: Int, part: Part? = nil)
            /// Minutes of practice that day.
            case minutes(Int)
        }

        /// Its identity.
        public let id: UUID
        /// The day it is for, and what it is.
        public let day: Date, text: String
        /// The number it reaches; nil for a goal in words, and in a reply
        /// from before goals had one.
        public var target: Target?

        /// `text` as a goal for `day`.
        public init(id: UUID = UUID(), day: Date, text: String) {
            self.id = id
            self.day = day
            self.text = text
        }

        /// A goal for `day` to reach `target`, said as Today says it, with
        /// `cleanInARow` the clean runs a tempo is held for: "Basket Case:
        /// 5 clean in a row at 90 BPM", "Basket Case: 10 clean in a row",
        /// "20 minutes of practice".
        public init(id: UUID = UUID(), day: Date, target: Target, cleanInARow: Int) {
            let on = [target.song, target.part?.name].compactMap { $0 }.joined(separator: ", ")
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

    /// This format's version; raised when a field changes meaning.
    public static let currentVersion = 1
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
    /// The person's time zone, by its identifier, which names the days
    /// they practiced on; nil in a report from before it was kept.
    public var timeZone: String?
    /// The report's sessions, lesson days and song statuses.
    public var sessions: [Session] = [], lessons: [Lesson] = [], songs: [SongStatus] = []
    /// The clean runs in a row a tempo is held for, as the person
    /// practices; the method's, for a report from before it was kept or
    /// one that says a number no practice could count by.
    public var cleanInARow: Int {
        get {
            savedCleanInARow.flatMap { (1...Self.mostInARow).contains($0) ? $0 : nil }
                ?? PracticeRules().cleanToPass
        }
        set { savedCleanInARow = newValue }
    }
    /// The most clean runs in a row a report can count by: Settings offers
    /// far fewer, and a report from another Mac can say anything.
    private static let mostInARow = 100
    private var savedCleanInARow: Int?
    /// A reply's reviewer.
    public var reviewer = ""
    /// A reply's comments.
    public var comments: [Comment] = []
    /// A reply's suggested goals.
    public var suggestedGoals: [SuggestedGoal] = []
    /// A reply's progress marks: new statuses for songs.
    public var marks: [SongStatus] = []
    /// A reply's comments, goals and marks taken out since an earlier
    /// send, by identity, for that send to be taken back; none in a reply
    /// from before they were said.
    public var takenBack: [UUID] {
        get { savedTakenBack ?? [] }
        set { savedTakenBack = newValue }
    }
    private var savedTakenBack: [UUID]?
    /// The person's takes that go along, their files in `recordings/`.
    /// Empty in a report made before recordings were carried.
    public var recordings: [Recording] {
        get { savedRecordings ?? [] }
        set { savedRecordings = newValue }
    }
    private var savedRecordings: [Recording]?

    private enum CodingKeys: String, CodingKey {
        case version, kind, id, personID, personName, from, to, createdAt, timeZone
        case sessions, lessons, songs, reviewer, comments, suggestedGoals, marks
        case savedRecordings = "recordings"
        case savedCleanInARow = "cleanInARow"
        case savedTakenBack = "takenBack"
    }

    /// A report on `person` for `interval`. Notes are left out on the days
    /// in `privateDays` (start of day). `fullSpeeds` are the songs' tempos
    /// at full speed, in BPM, and `sections` their sections, by path.
    @MainActor
    public static func make(
        from journal: Journal, for person: Person, in interval: DateInterval,
        privateDays: Set<Date> = [], fullSpeeds: [String: Int] = [:],
        sections: [String: [Part]] = [:],
        cleanInARow: Int = PracticeRules().cleanToPass, calendar: Calendar = .current,
        at date: Date = .now
    ) throws -> PracticeReport {
        var report = PracticeReport(
            kind: .report, id: UUID(), personID: person.id, personName: person.name,
            from: interval.start,
            to: interval.end, createdAt: date)
        report.timeZone = calendar.timeZone.identifier
        report.cleanInARow = cleanInARow
        let sessions = try journal.sessions(for: person, in: interval)
        let endings = try journal.endings(of: sessions)
        let lastHeld = try journal.lastHeldTempos(
            for: person, in: interval, inARow: cleanInARow, calendar: calendar)
        report.sessions = try sessions.map { session in
            let titles = try journal.details(of: session).mapValues(\.title)
            return Session(
                id: session.id, startedAt: session.startedAt,
                plannedMinutes: session.plannedMinutes,
                practicedMinutes: Int(((session.practicedSeconds ?? 0) / 60).rounded()),
                practicedSeconds: session.practicedSeconds ?? 0,
                song: session.songPath.map { URL(filePath: $0).lastPathComponent },
                steps: try session.orderedSteps.map { step in
                    var shared = try Step(step, titled: titles[step.order], in: journal)
                    if step.playsTheSessionsSong { shared.lastHeldBPM = lastHeld[session.id] }
                    return shared
                },
                feeling: session.feelingValue,
                note: privateDays.contains(calendar.startOfDay(for: session.startedAt))
                    ? "" : session.note,
                savedEnding: endings[session.id]?.rawValue,
                fullSpeedBPM: session.songPath.flatMap { fullSpeeds[$0] },
                help: try journal.help(in: session),
                heldBPM: try session.songPath.flatMap { song in
                    try journal.heldTempoLines(
                        of: [session], inARow: cleanInARow, calendar: calendar
                    )
                    .songs[song]?.map(\.bpm).max()
                },
                sections: session.songPath.flatMap { sections[$0] }.flatMap {
                    $0.isEmpty ? nil : $0
                })
        }
        report.lessons = try journal.lessonDays(for: person, in: interval).sorted().map { day in
            Lesson(
                day: day,
                feeling: try journal.lesson(on: day, for: person, calendar: calendar)?.feelingValue)
        }
        report.songs = try journal.statuses(for: person).map { path, status in
            SongStatus(
                id: UUID(), song: URL(filePath: path).lastPathComponent, status: status.rawValue)
        }
        .sorted { $0.song < $1.song }
        return report
    }

    /// The calendar its days are named by: the person's, in their time
    /// zone, so a reviewer elsewhere reads the days they practiced on;
    /// the reader's own for a report from before it was kept.
    public var calendar: Calendar {
        var calendar = Calendar.current
        if let zone = timeZone.flatMap(TimeZone.init(identifier:)) { calendar.timeZone = zone }
        return calendar
    }

    /// A moment in the last day it covers, to name that day by: `to` can
    /// be the start of the day after.
    public var lastDay: Date { max(from, to.addingTimeInterval(-1)) }

    /// An empty reply to this report, by `reviewer`.
    public func reply(by reviewer: String, at date: Date = .now) -> PracticeReport {
        var reply = PracticeReport(
            kind: .reply, id: id, personID: personID, personName: personName, from: from, to: to,
            createdAt: date)
        reply.reviewer = reviewer
        reply.timeZone = timeZone
        return reply
    }

    /// The file of `recording` in the package at `package`, named by its
    /// identity alone.
    public static func file(of recording: Recording, in package: URL) -> URL {
        package.appending(path: "recordings/\(recording.id.uuidString).flac")
    }

    /// Writes the package at `url`: `report.json`, and in `recordings/` a copy
    /// of each listed recording's file from `files` (by its identity).
    public func write(to url: URL, recordings files: [UUID: URL] = [:]) throws {
        try FileManager.default.createDirectory(
            at: url.appending(path: "recordings"), withIntermediateDirectories: true)
        for recording in recordings {
            guard let source = files[recording.id] else { continue }
            let destination = Self.file(of: recording, in: url)
            do {
                try FileManager.default.removeItem(at: destination)
            } catch let error as CocoaError where error.code == .fileNoSuchFile {
                // No earlier copy to replace.
            }
            try FileManager.default.copyItem(at: source, to: destination)
        }
        try FileCoding.encoder.encode(self).write(
            to: url.appending(path: "report.json"), options: .atomic)
    }

    /// The report or reply in the package at `url`.
    public static func read(from url: URL) throws -> PracticeReport {
        return try FileCoding.decoder.decode(
            PracticeReport.self, from: Data(contentsOf: url.appending(path: "report.json")))
    }
}

extension PracticeReport.Step {
    /// `step` as shared, titled `title`: its tally, and every rep with
    /// what else it was over and how far Key moved the song, from
    /// `journal`.
    @MainActor
    init(_ step: SessionStep, titled title: String?, in journal: Journal) throws {
        let tally = try journal.tally(of: step)
        let passageOf = try journal.passageOfEachRep(in: step)
        let keyShifts = try journal.keyShifts(ofRepsIn: step)
        let onceMore = try journal.onceMoreRepIDs(in: step)
        self.init(
            kind: step.kind, plannedMinutes: step.plannedMinutes, clean: tally.clean,
            missed: tally.missed, title: title, cleanTempos: tally.cleanTempos,
            changes: tally.changes,
            reps: step.orderedReps.map {
                PracticeReport.Rep(
                    isClean: $0.isClean, isColdRun: $0.isColdRun, tempoBPM: $0.tempoBPM,
                    over: passageOf[$0.id],
                    keyShift: keyShifts[$0.id].map(KeyShift.init(semitones:)),
                    run: onceMore.contains($0.id) ? .onceMore : nil)
            }, passages: tally.passages, runThrough: tally.runThrough)
    }
}

extension PracticeReport {
    /// One take of the person playing along, shared with the report.
    public struct Recording: Codable, Equatable, Sendable, Identifiable {
        /// The take's identity, which also names its file, so a report from
        /// anywhere can never point outside its own package.
        public let id: UUID
        /// The song it was played along with, by name.
        public let song: String
        /// When it was recorded.
        public let recordedAt: Date
        /// The song's speed while recording; 1 is as recorded.
        public let speed: Double

        /// A recording of `song` from `recordedAt`, played at `speed`.
        public init(id: UUID = UUID(), song: String, recordedAt: Date, speed: Double) {
            self.id = id
            self.song = song
            self.recordedAt = recordedAt
            self.speed = speed
        }
    }
}

extension PracticeReport {
    /// The name `personName`'s report made at `date` is saved or shared
    /// under: their name and the day it is where they are, as "Sam
    /// 2026-12-13.practicekit". ISO 8601 alone says the day in UTC,
    /// already tomorrow on an evening in the Americas.
    public static func fileName(
        for personName: String, madeAt date: Date, in timeZone: TimeZone
    ) -> String {
        let day = date.formatted(Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day())
        return "\(personName) \(day).\(fileExtension)"
    }
}
