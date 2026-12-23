import Foundation
import Journal
import Practice
import PracticeVocabulary

extension SongMomentum {
    /// A song's momentum (docs/design.md, *Today*) from `practice`, its
    /// recent days as the journal keeps them
    /// (``Journal/Journal/recentPractice(ofSong:for:from:calendar:)``), a
    /// section named as the song names it now.
    public init(recent practice: RecentSongPractice, rules: PracticeRules) {
        self.init(
            recent: practice.days, at: practice.tempo, sectionNames: practice.sectionNames,
            rules: rules)
    }

    /// A song's momentum from `recent`, the days of its last weeks as
    /// their summaries keep them: by each day it was practiced, a rep
    /// marked in a step that plays it in its own session, its best clean
    /// run of the whole song and of each section played alone, cold runs
    /// included, read at `tempo`; with no tempo recorded, by whether a
    /// step on the song passed that day. A day it was only run through,
    /// in another song's session, isn't one of them. A section stuck is
    /// named by `sectionNames`.
    public init(
        recent: DaySummaries, at tempo: SongTempo?, sectionNames: [SectionID: String],
        rules: PracticeRules
    ) {
        let practiced = recent.songs.filter(\.value.practiced)
        let days = practiced.keys.sorted { $0.day < $1.day }.map { key in
            MomentumDay(key, practiced[key] ?? SongDayFacts(), sections: recent.sections, at: tempo)
        }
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
    let bestOfSong: Int?
    /// Each section's best clean run played alone, in BPM.
    let bestOfSection: [SectionID: Int]
    /// Whether a step on the song passed: another step's pass, a scale's
    /// or chord changes', says nothing of the song.
    let passed: Bool

    /// The day `key`, as `facts` and the day's `sections` keep it, read
    /// at `tempo`.
    init(
        _ key: SongDayKey, _ facts: SongDayFacts, sections: [SectionDayKey: SectionDayFacts],
        at tempo: SongTempo?
    ) {
        func bpm(_ speed: Double?) -> Int? { speed.flatMap { tempo?.bpm(atSpeed: $0) } }
        bestOfSong = bpm(facts.bestSpeed)
        bestOfSection = sections.reduce(into: [:]) { best, section in
            guard section.key.song == key.song, section.key.day == key.day,
                let bpm = bpm(section.value.bestSpeed)
            else { return }
            best[section.key.section] = bpm
        }
        passed = facts.passed
    }
}
