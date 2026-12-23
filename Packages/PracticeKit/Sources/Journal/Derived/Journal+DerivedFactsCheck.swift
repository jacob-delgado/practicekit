import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// Debug builds' check of a write before it saves: each person's day
    /// the write changed an input of, by a row it inserted or changed (a
    /// rep, a run through, a step or an ended session's own row, or a
    /// summary itself), is folded afresh from its rows and compared with
    /// its summaries, speeds to a billionth. A day whose summaries differ
    /// fails the write (``Failure/derivedFactsNotKept``): a write into an
    /// ended session that skipped its recompute. It never writes, and
    /// leaves out anyone being removed.
    func checkDerivedFactsKept() throws {
        var touched: [PersistentIdentifier: (person: Person, days: Set<DayNumber>)] = [:]
        for model in context.insertedModelsArray + context.changedModelsArray {
            guard let (person, day) = Self.summaryDay(touchedBy: model) else { continue }
            touched[person.persistentModelID, default: (person, [])].days.insert(day)
        }
        guard !touched.isEmpty else { return }
        let removed = Set(try idsOfPeopleRemoved())
        for (personID, (person, days)) in touched where !removed.contains(person.id) {
            let span = SummaryDays.days(days.map(\.rawValue))
            let folded = Self.daySummaries(
                of: try context.fetch(Self.endedSessions(of: personID, on: span)))
            let kept = try Self.keptDaySummaries(of: personID, on: span, in: context)
            if let day = folded.differing(from: kept).firstDay {
                throw Failure.derivedFactsNotKept(
                    "the day summaries of person \(person.id) on day \(day.rawValue)")
            }
        }
    }

    /// The person and day whose summaries `model` is an input of, or one
    /// of; nil for a row of no ended session's.
    private static func summaryDay(
        touchedBy model: any PersistentModel
    ) -> (Person, DayNumber)? {
        switch model {
        case let rep as RepRecord: endedDay(of: rep.step.session)
        case let run as RunThroughRecord: endedDay(of: run.rep.step.session)
        case let step as SessionStep: endedDay(of: step.session)
        case let session as PracticeSession: endedDay(of: session)
        case let row as SongDaySummary: (row.person, row.day)
        case let row as SectionDaySummary: (row.person, row.day)
        default: nil
        }
    }

    private static func endedDay(of session: PracticeSession) -> (Person, DayNumber)? {
        session.endedAt == nil ? nil : (session.person, session.day)
    }
}

/// The keys two sets of day summaries hold otherwise: each one has and
/// the other hasn't, and each whose facts differ, speeds compared to a
/// billionth.
struct DifferingDays {
    /// The songs' days.
    var songs: Set<SongDayKey> = []
    /// The sections' days.
    var sections: Set<SectionDayKey> = []

    /// The first of their days; nil when they agree.
    var firstDay: DayNumber? {
        (songs.map(\.day) + sections.map(\.day)).min()
    }
}

extension DaySummaries {
    /// The keys `other` keeps otherwise.
    func differing(from other: DaySummaries) -> DifferingDays {
        DifferingDays(
            songs: Set(songs.keys).union(other.songs.keys).filter {
                songs[$0]?.compared != other.songs[$0]?.compared
            },
            sections: Set(sections.keys).union(other.sections.keys).filter {
                sections[$0]?.compared != other.sections[$0]?.compared
            })
    }
}

extension SongDayFacts {
    /// Its facts as derived facts compare them, each speed to a
    /// billionth.
    fileprivate var compared: [Int64?] {
        [
            practiced ? 1 : 0, ranThrough ? 1 : 0, heldSpeed?.quantized,
            fastestSpeed?.quantized, bestSpeed?.quantized, coldRun?.speed.quantized,
            coldRun.map { $0.isClean ? 1 : 0 }, coldRun.map { $0.isGuitarOff ? 1 : 0 },
            coldRun.map { $0.isKeyShifted ? 1 : 0 }, coldRanOverAPart ? 1 : 0, passed ? 1 : 0,
            lastSpeed?.quantized,
        ]
    }
}

extension SectionDayFacts {
    /// Its speeds as derived facts compare them, each to a billionth.
    fileprivate var compared: [Int64?] {
        [heldSpeed?.quantized, fastestSpeed?.quantized, bestSpeed?.quantized]
    }
}

extension Double {
    /// Rounded to a billionth, as derived facts compare it, so a change
    /// in its last bits (a library's rounding) compares the same; one too
    /// large to round so, by its bits.
    var quantized: Int64 {
        Int64(exactly: (self * 1e9).rounded()) ?? Int64(bitPattern: bitPattern)
    }
}
