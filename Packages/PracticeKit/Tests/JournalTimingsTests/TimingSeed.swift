import Foundation
import Journal
import PracticeVocabulary

/// The journal `just journal-timings` reads: a decade of three people's
/// daily practice on 300 songs, written through the journal's own writes. Ana,
/// the person timed, works one song alone for her last 1,000 days, as a
/// novice who stays with a song for months does, with a harder one of no
/// known tempo every third day; she can play 100 songs and reviews one a
/// day. Ben and Cara move to a new song every two weeks.
@MainActor
struct TimingSeed {
    static let days = 3_650
    static let concentratedDays = 1_000
    static let calendar = Calendar.current
    /// The decade's first day, at its start.
    static let first = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_482_300_000))
    /// Noon on the day after the decade: the moment each screen reads at.
    static let now = first.addingTimeInterval(Double(days) * 86_400 + 12 * 3_600)
    static let names = ["Ana", "Ben", "Cara"]
    /// The scale everyone plays from memory each day, passed before.
    static let scale = "A-minorPentatonic-1"

    let journal: Journal
    let songs: [SongID]
    private let sections: [SongID: [SongSection]]
    private var random = Random(state: 7)

    /// The songs the shape names, by their place in `songs`.
    enum Place {
        /// Ana's song for her last 1,000 days, at 100 BPM.
        static let concentrated = 0
        /// Ana's harder song, of no known tempo, played in parts.
        static let noTempo = 30
        /// Ana's learned songs, each reviewed in turn.
        static let learned = 100..<200
    }

    /// Writes the decade into a new journal in `folder`.
    static func seed(into folder: URL) throws {
        var seed = try TimingSeed(journal: Journal(storage: .folder(folder)))
        let people = try names.map { try seed.journal.addPerson(named: $0, role: .student) }
        for person in people {
            try seed.journal.pass(
                "box", of: scale, allParts: ["box"], for: person,
                at: first.addingTimeInterval(-86_400))
        }
        for song in Place.learned.map({ seed.songs[$0] }) {
            try seed.journal.setStatus(
                .ableToPlay, of: song, for: people[0], at: first.addingTimeInterval(-86_400))
        }
        for day in 0..<days {
            for (index, person) in people.enumerated() {
                try seed.practice(day: day, as: index, person: person)
            }
        }
    }

    private init(journal: Journal) throws {
        self.journal = journal
        var songs: [SongID] = []
        var sections: [SongID: [SongSection]] = [:]
        for index in 0..<300 {
            let song = SongID()
            try journal.begin(
                FoundSong(
                    id: song, title: "Song \(index)", recordingSeconds: 180, stemsID: UUID(),
                    foundTempoBPM: index == Place.noTempo ? nil : 100),
                at: Self.first.addingTimeInterval(-2 * 86_400))
            try journal.finish(song, at: Self.first.addingTimeInterval(-2 * 86_400))
            var parts = try journal.sections(of: song)
            for (order, name) in ["Intro", "Verse", "Chorus", "Bridge"].enumerated() {
                parts.add(
                    SongSection(name: name, start: Double(order) * 40, end: Double(order + 1) * 40))
            }
            try journal.setSections(parts, of: song)
            sections[song] = try journal.sections(of: song).all
            songs.append(song)
        }
        self.songs = songs
        self.sections = sections
    }

    /// The song person `index` works on, `day` days in, and Ana's second
    /// sitting's on her harder song every third day of her last 1,000.
    private func songs(on day: Int, for index: Int) -> [SongID] {
        guard index == 0 else { return [songs[(day / 14 + 150 * (index - 1)) % songs.count]] }
        guard day >= Self.days - Self.concentratedDays else {
            return [songs[1 + (day / 90) % 29]]
        }
        let concentrated = songs[Place.concentrated]
        return day % 3 == 0 ? [concentrated, songs[Place.noTempo]] : [concentrated]
    }

    /// A day of practice for `person`, the `index`th, on nine days in ten.
    private mutating func practice(day: Int, as index: Int, person: Person) throws {
        guard random.next() % 10 != 0 else { return }
        let start = Self.calendar.date(byAdding: .day, value: day, to: Self.first) ?? Self.first
        let reviewed =
            index == 0
            ? songs[Place.learned.lowerBound + day % Place.learned.count]
            : songs[(day * 7) % songs.count]
        for (sitting, song) in songs(on: day, for: index).enumerated() {
            let at = start.addingTimeInterval(Double(18 + sitting * 2) * 3_600)
            let speed = 0.6 + 0.4 * Double(day % 90) / 90
            try sit(on: song, reviewing: reviewed, speed: speed, at: at, for: person)
        }
        try keepTheDay(day, of: song(on: day, for: index), at: start, for: person)
    }

    private func song(on day: Int, for index: Int) -> SongID {
        songs(on: day, for: index)[0]
    }
}

/// A sitting: the method's steps, each with its reps.
extension TimingSeed {
    private mutating func sit(
        on song: SongID, reviewing reviewed: SongID, speed: Double, at start: Date,
        for person: Person
    ) throws {
        let session = try journal.startSession(
            for: person, song: song,
            steps: [
                .init(step: .tune, minutes: 2), .init(step: .coldRun, minutes: 3),
                .init(step: .song, minutes: 10), .init(step: .eyesClosed, minutes: 3),
                .init(step: .review, minutes: 4, item: .song(reviewed)),
                .init(step: .warmUp, minutes: 3),
                .init(step: .scale, minutes: 5, item: .scale(id: Self.scale)),
                .init(step: .chordChanges, minutes: 3, item: .change(id: "G→C")),
            ], at: start)
        let steps = session.orderedSteps
        let tempo: RepTempo = song == songs[Place.noTempo] ? .unmeasured : .song(speed: speed)
        var minute = 0.0
        func next() -> Date {
            minute += 1
            return start.addingTimeInterval(minute * 60)
        }
        try journal.recordRep(
            clean: random.next() % 4 != 0, coldRun: true, tempo: tempo, in: steps[1], at: next())
        try playSongStep(steps[2], of: song, tempo: tempo, at: next)
        for _ in 0..<3 {
            try journal.recordRep(
                clean: random.next() % 5 != 0, coldRun: false, tempo: tempo, in: steps[3],
                at: next())
        }
        try review(in: steps[4], at: next())
        for (step, count) in [(steps[5], 1), (steps[6], 3), (steps[7], 3)] {
            for _ in 0..<count {
                try journal.recordRep(
                    clean: random.next() % 5 != 0, coldRun: false,
                    tempo: .metronome(bpm: 60 + Int(minute)), in: step, at: next())
            }
        }
        try journal.end(
            session, as: .finished, at: start.addingTimeInterval(1_800), pausedSeconds: 0,
            stepSeconds: steps.map { _ in 180 })
        try helpIfStuck(in: session, at: start)
    }

    /// The song step: five runs of the whole song, which hold its tempo
    /// when all are clean, then three of its parts.
    private mutating func playSongStep(
        _ step: SessionStep, of song: SongID, tempo: RepTempo, at next: () -> Date
    ) throws {
        for _ in 0..<5 {
            try journal.recordRep(
                clean: random.next() % 5 != 0, coldRun: false, tempo: tempo, in: step,
                at: next())
        }
        let parts = sections[song] ?? []
        for index in 0..<3 where !parts.isEmpty {
            let part = parts[(index + Int(random.next() % 4)) % parts.count]
            try journal.recordRep(
                clean: random.next() % 5 != 0, coldRun: false, tempo: tempo,
                covering: .section(id: part.id, name: part.name), in: step, at: next())
        }
    }

    /// A review's run through the whole song, rated.
    private mutating func review(in step: SessionStep, at playedAt: Date) throws {
        let stopped = random.next() % 4 == 0
        try journal.recordRep(
            clean: !stopped, coldRun: false, tempo: .song(speed: 1), in: step, at: playedAt)
        try journal.keepRunThrough(
            ReviewRun.Rating(kind: .review, ending: stopped ? .stopped : .clean),
            ofRunAt: playedAt, in: step)
    }

    /// Help shown and a slow-down taken, a sitting in three.
    private mutating func helpIfStuck(in session: PracticeSession, at start: Date) throws {
        guard random.next() % 3 == 0 else { return }
        try journal.recordHelpShown(.missesInARow, in: session, at: start + 600)
        try journal.recordHelpTaken(.slowDownBy, slowDownShare: 0.1, in: session, at: start + 610)
    }
}

/// The rest of a practice day: goals, cards, the quiz, scales, changes,
/// plays and lessons.
extension TimingSeed {
    private mutating func keepTheDay(
        _ day: Int, of song: SongID, at start: Date, for person: Person
    ) throws {
        let morning = start.addingTimeInterval(8 * 3_600)
        try journal.addGoal(.words("Verse by heart"), source: .person, for: person, on: morning)
        if song != songs[Place.noTempo] {
            try journal.addGoal(
                .tempo(.speed(0.9), on: .song(song)), source: .person, for: person, on: morning)
        }
        for card in 0..<10 {
            try journal.review(
                card: "card-\((day * 10 + card) % 120)", wasRight: random.next() % 4 != 0,
                box: 1 + card % 3, for: person, at: morning.addingTimeInterval(Double(card) * 10))
        }
        if day % 10 < 7 { try quiz(at: morning.addingTimeInterval(600), for: person) }
        try journal.recordColdRun(
            of: Self.scale, clean: random.next() % 3 != 0, for: person,
            at: morning.addingTimeInterval(900))
        try journal.recordChanges(
            40, of: "G→C", in: song, for: person, at: morning.addingTimeInterval(960))
        if day % 7 == 0 { try journal.setLessonDay(true, on: morning, for: person) }
        if song == songs[Place.concentrated] { try playAlone(song, at: morning, for: person) }
    }

    /// The day's quiz: seven questions.
    private mutating func quiz(at start: Date, for person: Person) throws {
        guard let quiz = try journal.startQuiz(for: person, at: start) else { return }
        for order in 0..<7 {
            try journal.record(
                QuizDay.Answer(
                    order: order, questionID: "q\(random.next() % 400)", topic: "intervals",
                    rank: 1 + order % 5, outcome: random.next() % 3 == 0 ? .wrong : .right,
                    choice: "A", seconds: 6),
                in: quiz)
        }
        try journal.endQuiz(quiz, early: false, at: start.addingTimeInterval(60))
    }

    /// Ten plays of `song` outside a session.
    private func playAlone(_ song: SongID, at start: Date, for person: Person) throws {
        for play in 0..<10 {
            try journal.recordPlay(
                of: song, for: person, from: start.addingTimeInterval(1_200 + Double(play) * 120),
                seconds: 30)
        }
    }
}

/// A fixed sequence of numbers, so every seed is the same decade.
struct Random {
    var state: UInt64

    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state >> 33
    }
}
