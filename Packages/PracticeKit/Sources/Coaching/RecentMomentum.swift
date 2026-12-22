import Foundation
import Journal
import Practice
import PracticeVocabulary

extension SongMomentum {
    /// A song's momentum (docs/design.md, *Today*) from `sessions`, its
    /// own of the last days as the journal keeps them, each counting on
    /// the day it started by `calendar`.
    public init(recent sessions: [PracticeSession], calendar: Calendar, rules: PracticeRules) {
        self.init(
            recent: sessions.map { SessionFacts($0, calendar: calendar) },
            at: sessions.lazy.compactMap(\.songTempo).first,
            sectionNames: sessions.reduce(into: [:]) { names, session in
                names.merge(session.sectionNames) { _, now in now }
            },
            calendar: calendar, rules: rules)
    }

    /// A song's momentum from `recent`, its sessions of the last days,
    /// each counting on the day it started by `calendar`: by each day's
    /// best clean run of the whole song and of each section played alone,
    /// cold runs included, read at `tempo`; with no tempo recorded, by
    /// whether a step on the song passed that day. A section stuck is
    /// named by `sectionNames`.
    public init(
        recent: [SessionFacts], at tempo: SongTempo?, sectionNames: [SectionID: String],
        calendar: Calendar, rules: PracticeRules
    ) {
        let byDay = Dictionary(grouping: recent) { calendar.startOfDay(for: $0.startedAt) }
        let days = byDay.keys.sorted().map { MomentumDay(byDay[$0] ?? [], at: tempo) }
        let sections = Set(days.flatMap(\.bestOfSection.keys))
        let verdict = PracticeProgress.tempo(
            wholeSongByDay: days.map(\.bestOfSong),
            sectionsByDay: Dictionary(
                uniqueKeysWithValues: sections.map { id in (id, days.map { $0.bestOfSection[id] }) }
            ),
            rules: rules)
        self.init(
            verdict, passedByDay: days.map(\.passed), sectionNames: sectionNames, rules: rules)
    }
}

/// One day of a song's practice, as momentum weighs it.
private struct MomentumDay {
    /// The best clean run of the whole song, in BPM.
    private(set) var bestOfSong: Int?
    /// Each section's best clean run played alone, in BPM.
    private(set) var bestOfSection: [SectionID: Int] = [:]
    /// Whether a step on the song passed: another step's pass, a scale's
    /// or chord changes', says nothing of the song.
    let passed: Bool

    /// The day of `sessions`, read at `tempo`.
    init(_ sessions: [SessionFacts], at tempo: SongTempo?) {
        let steps = sessions.flatMap(\.steps).filter(\.playsTheSessionsSong)
        for stretch in steps.flatMap(\.stretches) {
            guard let best = stretch.reps.filter(\.isClean).compactMap({ $0.bpm(on: tempo) }).max()
            else { continue }
            switch stretch.coverage {
            case .wholeSong: bestOfSong = max(bestOfSong ?? best, best)
            case .section(let id): bestOfSection[id] = max(bestOfSection[id] ?? best, best)
            case .loop, .clickAlone: continue
            }
        }
        passed = steps.contains { $0.passed(inARow: PracticeMethod.cleanInARow) }
    }
}
