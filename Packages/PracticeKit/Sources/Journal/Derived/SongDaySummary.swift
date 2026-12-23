import Foundation
import PracticeVocabulary
import SwiftData

/// One song on one day a person practiced it or ran it through, in an
/// ended session. Derived from ended sessions by ``DaySummaryFold``;
/// written only by `rederive`: its columns are set only by
/// ``apply(_:)``, so a screen reads a few of these instead of a history.
@Model
public final class SongDaySummary {
    #Index<SongDaySummary>([\.person, \.song, \.dayValue])

    /// Whose day it was, one way.
    private(set) var person: Person
    /// The song, one way.
    private(set) var song: SongRecord
    /// The day, as a ``DayNumber`` raw value: its sessions' day.
    private(set) var dayValue: Int
    /// Whether a rep was marked in a step that plays the session's song.
    public private(set) var practiced = false
    /// Whether a run through the song was kept, in any session.
    public private(set) var ranThrough = false
    /// The fastest of the day's held runs, a share of full speed.
    public private(set) var heldSpeed: Double?
    /// The fastest clean warm rep of the whole song.
    public private(set) var fastestSpeed: Double?
    /// The fastest clean rep of the whole song, its cold run included.
    public private(set) var bestSpeed: Double?
    /// The speed of the day's first cold run of the whole song with one.
    public private(set) var coldRunSpeed: Double?
    /// Whether that cold run was clean; false with none.
    public private(set) var coldRunClean = false
    /// Whether that cold run left the song's guitar out; false with none.
    public private(set) var coldRunGuitarOff = false
    /// Whether Key moved the song for that cold run; false with none.
    public private(set) var coldRunKeyShifted = false
    /// Whether a cold run was played over a section or a loop, and none
    /// over the whole song.
    public private(set) var coldRanOverAPart = false
    /// Whether a step that plays the session's song passed.
    public private(set) var passed = false
    /// The speed the song was last played at, in the day's newest
    /// session with one.
    public private(set) var lastSpeed: Double?

    /// `person`'s day `day` of `song`, as `facts` say.
    init(person: Person, song: SongRecord, day: DayNumber, facts: SongDayFacts) {
        self.person = person
        self.song = song
        dayValue = day.rawValue
        apply(facts)
    }

    /// The day it is of.
    var day: DayNumber { DayNumber(kept: dayValue) }

    /// Its key: the song and the day.
    var key: SongDayKey { SongDayKey(song: song.songID, day: day) }

    /// What it keeps, as the fold gives it.
    var facts: SongDayFacts {
        SongDayFacts(
            practiced: practiced, ranThrough: ranThrough, heldSpeed: heldSpeed,
            fastestSpeed: fastestSpeed, bestSpeed: bestSpeed,
            coldRun: coldRunSpeed.map {
                DayColdRun(
                    speed: $0, isClean: coldRunClean, isGuitarOff: coldRunGuitarOff,
                    isKeyShifted: coldRunKeyShifted)
            },
            coldRanOverAPart: coldRanOverAPart, passed: passed, lastSpeed: lastSpeed)
    }

    /// Keeps `facts`, the fold's, leaving the row unchanged when it holds
    /// them already, so a recompute that finds nothing new changes nothing.
    func apply(_ facts: SongDayFacts) {
        guard facts != self.facts else { return }
        practiced = facts.practiced
        ranThrough = facts.ranThrough
        heldSpeed = facts.heldSpeed
        fastestSpeed = facts.fastestSpeed
        bestSpeed = facts.bestSpeed
        coldRunSpeed = facts.coldRun?.speed
        coldRunClean = facts.coldRun?.isClean ?? false
        coldRunGuitarOff = facts.coldRun?.isGuitarOff ?? false
        coldRunKeyShifted = facts.coldRun?.isKeyShifted ?? false
        coldRanOverAPart = facts.coldRanOverAPart
        passed = facts.passed
        lastSpeed = facts.lastSpeed
    }
}
