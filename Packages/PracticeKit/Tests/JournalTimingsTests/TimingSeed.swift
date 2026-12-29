import Foundation
import Journal
import Practice
import PracticeVocabulary
import Quiz

/// The journal `just journal-timings` reads: a decade of four people's
/// daily practice on 300 songs, written through the journal's own writes
/// in one time zone. Ana, the person timed, works one song alone for their
/// last 1,000 days, as a novice who stays with a song for months does,
/// at its full speed for the last 120 of them, with a harder one of no
/// known tempo every third day; they can play 100 songs and review one a
/// sitting, in the order Today offers them, and they practiced the morning
/// of the day timed. Ben and Cara move to a new song every two weeks. Sam
/// plays 6–10 minute plans, which review nothing, with three songs they
/// could play before the decade began and never reviewed since. Each set
/// up their settings as the decade began: their preferences, all four
/// rigs and three pedals, and Ana and Ben chose their sound devices.
@MainActor
struct TimingSeed {
    /// Raised with any change to what the seed writes, so a decade seeded
    /// otherwise is never timed as this one: the seed's folder is named
    /// by it.
    static let version = 10
    static let days = 3_650
    static let concentratedDays = 1_000
    /// Ana's last days on their song, played at its full speed.
    static let fullSpeedDays = 120
    /// Each song's tempo, but the one of no known tempo.
    static let fullSpeedBPM = 100
    /// The time zone the decade is seeded and timed in, whatever the
    /// Mac's, so the days the seed wrote are the days the reads find.
    static let timeZone = TimeZone(identifier: "America/Denver") ?? .gmt
    /// The Mac's calendar in ``timeZone``: `Calendar.current`, the
    /// journal's own, once the suite sets that zone.
    static let calendar = {
        var calendar = Calendar.current
        calendar.timeZone = timeZone
        return calendar
    }()
    /// The decade's first day, at its start.
    static let first = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_482_300_000))
    /// The day after the decade, at its start: the day timed.
    static let timedDay = calendar.date(byAdding: .day, value: days, to: first) ?? first
    /// Noon on the day timed, after its morning's practice: the moment
    /// each screen reads at.
    static let now = timedDay.addingTimeInterval(12 * 3_600)
    static let names = ["Ana", "Ben", "Cara", "Sam"]
    /// The scale everyone plays from memory each day, passed before.
    static let scale = "A-minorPentatonic-1"

    let journal: Journal
    let songs: [SongID]
    private let sections: [SongID: [SongSection]]
    private var random = Random(state: 7)
    /// Ana's learned songs as Today weighs them for review.
    private var learned: [SongID: ReviewTarget.LearnedSong] = [:]

    /// The people, by their place in ``names``.
    enum Who: Int {
        case ana, ben, cara, sam
    }

    /// The songs the shape names, by their place in `songs`.
    enum Place {
        /// Ana's song for their last 1,000 days, at 100 BPM.
        static let concentrated = 0
        /// Ana's harder song, of no known tempo, played in parts.
        static let noTempo = 30
        /// Ana's learned songs, each reviewed in turn.
        static let learned = 100..<200
        /// Sam's learned songs, never reviewed.
        static let neverReviewed = 200..<203
        /// The songs Sam works on, a month each.
        static let shortPlans = 210..<300
    }

    /// How many runs of its parts a song step plays after the whole
    /// song's: mostly a few, now and then a slip looped twenty times.
    private static let partRuns = [0, 1, 2, 3, 3, 4, 8, 20]

    /// Writes the decade into a new journal in `folder`.
    static func seed(into folder: URL) throws {
        var seed = try TimingSeed(journal: Journal(storage: .folder(folder)))
        let people = try names.map { try seed.journal.addPerson(named: $0, role: .student) }
        try seed.begin(for: people)
        try seed.keepSettings(of: people)
        for day in 0..<days {
            for (index, person) in people.enumerated() {
                try seed.practice(day: day, as: index, person: person)
            }
        }
        try seed.practice(
            on: days, from: timedDay, sittingAt: 9, as: Who.ana.rawValue, person: people[0])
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
                    foundTempoBPM: index == Place.noTempo ? nil : Double(Self.fullSpeedBPM)),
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

    /// The day before the decade: everyone's scale passed, and the songs
    /// Ana and Sam can play.
    private mutating func begin(for people: [Person]) throws {
        let dayBefore = Self.first.addingTimeInterval(-86_400)
        for person in people {
            try journal.pass("box", of: Self.scale, allParts: ["box"], for: person, at: dayBefore)
        }
        for song in Place.learned.map({ songs[$0] }) {
            try journal.setStatus(.ableToPlay, of: song, for: people[0], at: dayBefore)
            learned[song] = ReviewTarget.LearnedSong(song: song, lastReviewed: nil)
        }
        for song in Place.neverReviewed.map({ songs[$0] }) {
            try journal.setStatus(
                .ableToPlay, of: song, for: people[Who.sam.rawValue], at: dayBefore)
        }
    }

    /// Each person's settings as someone who set them up keeps them:
    /// their preferences, all four rigs, three pedals, and the sound
    /// devices Ana and Ben chose.
    private func keepSettings(of people: [Person]) throws {
        for (index, person) in people.enumerated() {
            try journal.updatePreferences(of: person, at: Self.first) {
                $0.songVolume = 0.8
                $0.loopRestSeconds = 2
                $0.showsLooper = true
                $0.pitchOfAHertz = 442
            }
            for slot in RigSlot.allCases {
                var rig = Rig.starters[slot.rawValue]
                var edit = RigEdit(of: rig)
                rig.name = "\(Self.names[index])'s \(rig.name)"
                edit.record(rig)
                try journal.updateRig(in: slot, of: person, with: edit)
            }
            try keepPedals(of: person)
            guard index < 2 else { continue }
            for role in [Person.SoundDeviceRole.input, .output] {
                try journal.chooseSoundDevice(
                    Person.ChosenSoundDevice(
                        uid: "Interface-\(index)", name: "Interface \(index)", modelUID: nil),
                    as: role, of: person, at: Self.first)
            }
        }
    }

    /// A foot switch for play and pause, two for Clean and Miss.
    private func keepPedals(of person: Person) throws {
        try journal.assign(
            MIDITrigger(kind: .controlChange, channel: 1, number: 64), to: .playPause, for: person)
        try journal.assign(
            MIDITrigger(kind: .controlChange, channel: 1, number: 65), to: .clean, for: person)
        try journal.assign(KeyTrigger(keyCode: 46), to: .miss, for: person)
    }

    /// The song person `index` works on, `day` days in, and Ana's second
    /// sitting's on their harder song every third day of their last 1,000.
    private func songs(on day: Int, for index: Int) -> [SongID] {
        guard index == Who.ana.rawValue else {
            return [songs[(day / 14 + 150 * (index - 1)) % songs.count]]
        }
        guard day >= Self.days - Self.concentratedDays else {
            return [songs[1 + (day / 90) % 29]]
        }
        let concentrated = songs[Place.concentrated]
        return day % 3 == 0 ? [concentrated, songs[Place.noTempo]] : [concentrated]
    }

    /// The share of its full speed `song` is played at, `day` days in:
    /// worked up from 0.6 over each 90 days, and Ana's song at full speed
    /// for their last ``fullSpeedDays``.
    private func speed(of song: SongID, on day: Int) -> Double {
        if song == songs[Place.concentrated], day >= Self.days - Self.fullSpeedDays { return 1 }
        return 0.6 + 0.4 * Double(day % 90) / 90
    }

    /// A day of practice for `person`, the `index`th, on nine days in ten.
    private mutating func practice(day: Int, as index: Int, person: Person) throws {
        guard random.next() % 10 != 0 else { return }
        let start = Self.calendar.date(byAdding: .day, value: day, to: Self.first) ?? Self.first
        guard index != Who.sam.rawValue else {
            let song = songs[Place.shortPlans.lowerBound + (day / 30) % Place.shortPlans.count]
            let speed = 0.6 + 0.4 * Double(day % 30) / 30
            try sitShort(
                on: song, speed: speed, at: start.addingTimeInterval(7 * 3_600), for: person)
            return
        }
        try practice(on: day, from: start, sittingAt: 18, as: index, person: person)
    }

    /// A day's sittings for `person`, the `index`th, from `hour` on the
    /// day beginning `start`, two hours apart, and the rest of the day.
    private mutating func practice(
        on day: Int, from start: Date, sittingAt hour: Int, as index: Int, person: Person
    ) throws {
        for (sitting, song) in songs(on: day, for: index).enumerated() {
            let at = start.addingTimeInterval(Double(hour + sitting * 2) * 3_600)
            let reviewed = review(for: index, on: day, of: song)
            let stopped = try sit(
                on: song, reviewing: reviewed, speed: speed(of: song, on: day), at: at,
                for: person)
            if index == Who.ana.rawValue { noteReview(of: reviewed, at: at, stopped: stopped) }
        }
        try keepTheDay(day, of: songs(on: day, for: index)[0], at: start, for: person)
    }

    /// The song person `index` reviews in a sitting on `song`, `day` days
    /// in: Ana's the first Today offers.
    private func review(for index: Int, on day: Int, of song: SongID) -> SongID {
        guard index == Who.ana.rawValue else { return songs[(day * 7) % songs.count] }
        let order = ReviewTarget.inOrder(
            learned: Place.learned.compactMap { learned[songs[$0]] }, recentSongs: [],
            todaysSong: song)
        return order.first?.song ?? songs[Place.learned.lowerBound]
    }

    /// Keeps Ana's review of `song` at `date`, stopped or not, as Today
    /// weighs it next.
    private mutating func noteReview(of song: SongID, at date: Date, stopped: Bool) {
        let before = learned[song]?.stoppedInARow ?? 0
        learned[song] = ReviewTarget.LearnedSong(
            song: song, lastReviewed: date, stoppedInARow: stopped ? before + 1 : 0)
    }
}

/// A sitting: the method's steps, each with its reps.
extension TimingSeed {
    /// A sitting's plan, its third step the song's, reviewing `reviewed`.
    static func sitting(reviewing reviewed: SongID) -> [SessionStep.Plan] {
        [
            .init(step: .tune, minutes: 2), .init(step: .coldRun, minutes: 3),
            .init(step: .song, minutes: 10), .init(step: .eyesClosed, minutes: 3),
            .init(step: .review, minutes: 4, item: .song(reviewed)),
            .init(step: .warmUp, minutes: 3),
            .init(step: .scale, minutes: 5, item: .scale(id: scale)),
            .init(step: .chordChanges, minutes: 3, item: .change(id: "G→C")),
        ]
    }

    /// A sitting of the method's steps, reviewing `reviewed`; whether its
    /// review stopped.
    private mutating func sit(
        on song: SongID, reviewing reviewed: SongID, speed: Double, at start: Date,
        for person: Person
    ) throws -> Bool {
        let session = try journal.startSession(
            for: person, song: song, steps: Self.sitting(reviewing: reviewed), at: start)
        let steps = session.orderedSteps
        let tempo: RepTempo = song == songs[Place.noTempo] ? .unmeasured : .song(speed: speed)
        var minute = 0.0
        func next() -> Date {
            minute += 1
            return start.addingTimeInterval(minute * 60)
        }
        // At full speed, the cold run tries the song alone.
        try journal.recordRep(
            clean: random.next() % 4 != 0, coldRun: true, tempo: tempo,
            guitar: speed >= 1 ? .silent : .heard, in: steps[1], at: next())
        try playSongStep(steps[2], of: song, tempo: tempo, at: next)
        for _ in 0..<3 {
            try journal.recordRep(
                clean: random.next() % 5 != 0, coldRun: false, tempo: tempo, in: steps[3],
                at: next())
        }
        let stopped = try review(in: steps[4], at: next())
        for (step, count) in [(steps[5], 1), (steps[6], 3), (steps[7], 3)] {
            for _ in 0..<count {
                try journal.recordRep(
                    clean: random.next() % 5 != 0, coldRun: false,
                    tempo: .metronome(bpm: 60 + Int(minute)), in: step, at: next())
            }
        }
        try journal.end(
            session, as: .finished, at: start.addingTimeInterval(1_800),
            measured: .init(
                pausedSeconds: 0, tuningSeconds: 180, stepSeconds: steps.map { _ in 180 }))
        try helpIfStuck(in: session, at: start)
        return stopped
    }

    /// A 6–10 minute sitting, as its template plans it: no review, and a
    /// few reps.
    private mutating func sitShort(
        on song: SongID, speed: Double, at start: Date, for person: Person
    ) throws {
        let session = try journal.startSession(
            for: person, song: song,
            steps: [
                .init(step: .tune, minutes: 1), .init(step: .hearIt, minutes: 1),
                .init(step: .warmUp, minutes: 2),
                .init(step: .scale, minutes: 3, item: .scale(id: Self.scale)),
                .init(step: .chordChanges, minutes: 3, item: .change(id: "G→C")),
                .init(step: .song, minutes: 5), .init(step: .eyesClosed, minutes: 1),
            ], at: start)
        let steps = session.orderedSteps
        var minute = 0.0
        func next() -> Date {
            minute += 1
            return start.addingTimeInterval(minute * 60)
        }
        for step in steps[2...4] {
            try journal.recordRep(
                clean: random.next() % 5 != 0, coldRun: false,
                tempo: .metronome(bpm: 60 + Int(minute)), in: step, at: next())
        }
        for step in [steps[5], steps[5], steps[5], steps[6]] {
            try journal.recordRep(
                clean: random.next() % 4 != 0, coldRun: false, tempo: .song(speed: speed),
                in: step, at: next())
        }
        try journal.end(
            session, as: .finished, at: start.addingTimeInterval(600),
            measured: .init(pausedSeconds: 0, tuningSeconds: 60, stepSeconds: steps.map { _ in 60 })
        )
    }

    /// The song step: five runs of the whole song, which hold its tempo
    /// when all are clean, then its parts, a few or many.
    private mutating func playSongStep(
        _ step: SessionStep, of song: SongID, tempo: RepTempo, at next: () -> Date
    ) throws {
        for _ in 0..<5 {
            try journal.recordRep(
                clean: random.next() % 5 != 0, coldRun: false, tempo: tempo, in: step,
                at: next())
        }
        let parts = sections[song] ?? []
        let runs = Self.partRuns[Int(random.next() % UInt64(Self.partRuns.count))]
        for index in 0..<runs where !parts.isEmpty {
            let part = parts[(index + Int(random.next() % 4)) % parts.count]
            try journal.recordRep(
                clean: random.next() % 5 != 0, coldRun: false, tempo: tempo,
                covering: .section(id: part.id, name: part.name), in: step, at: next())
        }
    }

    /// A review's run through the whole song, rated; whether it stopped.
    private mutating func review(in step: SessionStep, at playedAt: Date) throws -> Bool {
        let stopped = random.next() % 4 == 0
        try journal.recordRep(
            clean: !stopped, coldRun: false, tempo: .song(speed: 1), in: step, at: playedAt)
        try journal.keepRunThrough(
            ReviewRun.Rating(kind: .review, ending: stopped ? .stopped : .clean),
            ofRunAt: playedAt, in: step)
        return stopped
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

    /// The day's quiz: seven of the bank's questions, each under its own
    /// topic and rank, as the quiz asks them.
    private mutating func quiz(at start: Date, for person: Person) throws {
        guard let quiz = try journal.startQuiz(for: person, at: start) else { return }
        for order in 0..<7 {
            let question = QuizBank.all[Int(random.next() % UInt64(QuizBank.all.count))]
            try journal.record(
                QuizDay.Answer(
                    order: order, questionID: question.id, topic: question.topic.rawValue,
                    rank: question.rank.rawValue,
                    outcome: random.next() % 3 == 0 ? .wrong : .right, choice: "A", seconds: 6),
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
