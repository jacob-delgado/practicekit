import CryptoKit
import Foundation
import PracticeVocabulary

extension Journal {
    /// The fingerprint of the rules and folds this build derives a
    /// person's rows with. A person whose rows were built with another
    /// (``Person``'s, kept as their rows were last rebuilt) reads none of
    /// them until they are rebuilt
    /// (``rebuildDerivedFacts(for:sessionsASlice:between:progress:)``).
    public nonisolated static let derivedFactsFingerprint = derivedFactsFingerprint(
        inARow: PracticeMethod.cleanInARow)

    /// The fingerprint of the rules and folds with `inARow` clean warm
    /// reps in a row holding a tempo: SHA-256, in hex, over the rules and
    /// what each fold gives of the golden history (``GoldenHistory``),
    /// each keyed collection in order and each double to a billionth, so
    /// neither a hash seed nor a library's last bit moves it. A change to
    /// a fold that moves any output moves it.
    public nonisolated static func derivedFactsFingerprint(inARow: Int) -> String {
        var bytes = FingerprintBytes()
        bytes.add(inARow)
        bytes.add(PracticeMethod.fullSpeed)
        bytes.add(GoldenHistory.daySummaries(inARow: inARow))
        for (song, facts) in GoldenHistory.reviewFacts {
            bytes.add(song.uuid.uuidString)
            bytes.add(facts.fromScratch)
            bytes.add(facts.continued)
        }
        let quiz = GoldenHistory.quizDaysFolded
        for (day, facts) in quiz.days {
            bytes.add(day.rawValue)
            bytes.add(facts)
        }
        for question in quiz.latest.keys.sorted() {
            guard let latest = quiz.latest[question] else { continue }
            bytes.add(question)
            bytes.add(latest.day.rawValue)
            bytes.add(latest.order)
            bytes.add(latest.outcome.rawValue)
        }
        return SHA256.hash(data: bytes.data).map { String(format: "%02x", $0) }.joined()
    }
}

extension GoldenHistory {
    /// The day summaries of its ended sessions, the ones only a fold
    /// reads among them, with `inARow` clean warm reps in a row holding.
    static func daySummaries(inARow: Int) -> DaySummaries {
        let ended = (sessions + foldOnlySessions).filter { $0.endedAt != nil }
        return DaySummaryFold.fold(
            ended.enumerated().map { $1.facts(id: id(0x10 + UInt8($0))) },
            runs: ended.flatMap(\.runs), inARow: inARow)
    }

    /// Each song's whole reviews in its ended sessions, by its id in
    /// order: from scratch and counted on from none, which agree.
    static var reviewFacts: [(SongID, (fromScratch: ReviewFacts, continued: ReviewFacts))] {
        let runs = sessions.filter { $0.endedAt != nil }.flatMap(\.runs)
            .sorted { $0.playedAt < $1.playedAt }
        return songs.sorted { $0.id.uuid.uuidString < $1.id.uuid.uuidString }.map { song in
            let since = song.placed.status.canPlay ? song.placed.at : nil
            let own = runs.filter { $0.song == song.id }
            return (
                song.id,
                (
                    ReviewFold.fromScratch(newestFirst: own.reversed(), since: since),
                    ReviewFold.continue(.none, with: own, since: since)
                )
            )
        }
    }

    /// Its ended quiz days folded in turn, oldest first, and the latest
    /// answer to each question they hold.
    static var quizDaysFolded:
        (days: [(DayNumber, QuizDayFacts)], latest: [String: QuizLatestAnswer])
    {
        var previous = QuizStandingsFold.start
        var days: [(DayNumber, QuizDayFacts)] = []
        var latest: [String: QuizLatestAnswer] = [:]
        for quizDay in quizDays.filter({ $0.endedAt != nil }).sorted(by: { $0.day < $1.day }) {
            previous = QuizStandingsFold.fold(previous, answers: quizDay.answers)
            days.append((quizDay.day, previous))
            latest.merge(QuizStandingsFold.latest(of: quizDay.answers, on: quizDay.day)) { $1 }
        }
        return (days, latest)
    }
}

extension GoldenSession {
    /// It as the folds read it, as `id`.
    @_spi(DerivedFactsTesting)
    public func facts(id: UUID) -> SessionFacts {
        SessionFacts(
            id: id, startedAt: startedAt, day: day, song: song,
            steps: steps.map { StepFacts(step: $0.step, part: $0.part, reps: $0.reps) })
    }

    /// The runs through its reviews kept, as the folds read them.
    @_spi(DerivedFactsTesting)
    public var runs: [RunFacts] {
        steps.compactMap { step in
            guard let rating = step.rating, let song = step.reviewed, let run = step.reps.first
            else { return nil }
            let miss =
                rating.ending == .keptGoing || rating.ending == .stopped ? rating.ending : nil
            return RunFacts(
                song: song, day: day, playedAt: run.playedAt, kind: rating.kind,
                part: rating.part?.id, isClean: run.isClean, miss: miss)
        }
    }
}

/// The bytes a fingerprint hashes: each value in a fixed encoding, a
/// string with its length first and a double to a billionth.
struct FingerprintBytes {
    private(set) var data = Data()

    mutating func add(_ value: Int) {
        withUnsafeBytes(of: Int64(value).littleEndian) { data.append(contentsOf: $0) }
    }

    mutating func add(_ value: Bool) {
        data.append(value ? 1 : 0)
    }

    mutating func add(_ value: Double) {
        add(Int(value.quantized))
    }

    mutating func add(_ value: Double?) {
        add(value != nil)
        if let value { add(value) }
    }

    mutating func add(_ value: Date?) {
        add(value?.timeIntervalSince1970)
    }

    mutating func add(_ value: String) {
        add(value.utf8.count)
        data.append(contentsOf: value.utf8)
    }

    mutating func add(_ summaries: DaySummaries) {
        let songs = summaries.songs.sorted {
            ($0.key.song.uuid.uuidString, $0.key.day) < ($1.key.song.uuid.uuidString, $1.key.day)
        }
        add(songs.count)
        for (key, facts) in songs {
            add(key.song.uuid.uuidString)
            add(key.day.rawValue)
            add(facts)
        }
        let sections = summaries.sections.sorted {
            ($0.key.song.uuid.uuidString, $0.key.section.text, $0.key.day)
                < ($1.key.song.uuid.uuidString, $1.key.section.text, $1.key.day)
        }
        add(sections.count)
        for (key, facts) in sections {
            add(key.song.uuid.uuidString)
            add(key.section.text)
            add(key.day.rawValue)
            add(facts.heldSpeed)
            add(facts.fastestSpeed)
            add(facts.bestSpeed)
        }
    }

    mutating func add(_ facts: SongDayFacts) {
        add(facts.practiced)
        add(facts.ranThrough)
        add(facts.heldSpeed)
        add(facts.fastestSpeed)
        add(facts.bestSpeed)
        add(facts.coldRun != nil)
        if let coldRun = facts.coldRun {
            add(coldRun.speed)
            add(coldRun.isClean)
            add(coldRun.isGuitarOff)
            add(coldRun.isKeyShifted)
        }
        add(facts.coldRanOverAPart)
        add(facts.passed)
        add(facts.lastSpeed)
    }

    mutating func add(_ facts: ReviewFacts) {
        add(facts.lastWholeReviewAt)
        add(facts.stoppedInARow)
    }

    mutating func add(_ facts: QuizDayFacts) {
        add(facts.answerCount)
        for topic in QuizTopic.allCases.sorted() {
            add(topic.rawValue)
            add(facts.misses[topic] ?? 0)
            add(facts.standings[topic] != nil)
            if let standing = facts.standings[topic] {
                add(standing.rating)
                add(standing.answered)
                add(standing.best.rawValue)
            }
        }
    }
}
