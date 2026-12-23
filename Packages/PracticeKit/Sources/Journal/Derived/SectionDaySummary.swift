import Foundation
import PracticeVocabulary
import SwiftData

/// One section of a song on one day a person held it, or played it
/// clean, in an ended session: its three speeds, at least one of them.
/// Derived from ended sessions by ``DaySummaryFold``; written only by
/// `rederive`: its columns are set only by ``apply(_:)``. The section
/// is named by its identity, a value, never a link, so a summary never
/// keeps a section alive.
@Model
public final class SectionDaySummary {
    #Index<SectionDaySummary>([\.person, \.song, \.dayValue])

    /// Whose day it was, one way.
    private(set) var person: Person
    /// The section's song, one way.
    private(set) var song: SongRecord
    /// The section's identity.
    public private(set) var sectionID: UUID
    /// The day, as a ``DayNumber`` raw value: its sessions' day.
    private(set) var dayValue: Int
    /// The fastest of the day's held runs over it, a share of full speed.
    public private(set) var heldSpeed: Double?
    /// Its fastest clean warm rep.
    public private(set) var fastestSpeed: Double?
    /// Its fastest clean rep, a cold run included.
    public private(set) var bestSpeed: Double?

    /// `person`'s day `day` of `section` of `song`, as `facts` say.
    init(
        person: Person, song: SongRecord, section: SectionID, day: DayNumber,
        facts: SectionDayFacts
    ) {
        self.person = person
        self.song = song
        sectionID = section.uuid
        dayValue = day.rawValue
        apply(facts)
    }

    /// The day it is of.
    var day: DayNumber { DayNumber(kept: dayValue) }

    /// Its key: the song, the section and the day.
    var key: SectionDayKey {
        SectionDayKey(song: song.songID, section: SectionID(sectionID), day: day)
    }

    /// What it keeps, as the fold gives it.
    var facts: SectionDayFacts {
        SectionDayFacts(heldSpeed: heldSpeed, fastestSpeed: fastestSpeed, bestSpeed: bestSpeed)
    }

    /// Keeps `facts`, the fold's, leaving the row unchanged when it holds
    /// them already.
    func apply(_ facts: SectionDayFacts) {
        guard facts != self.facts else { return }
        heldSpeed = facts.heldSpeed
        fastestSpeed = facts.fastestSpeed
        bestSpeed = facts.bestSpeed
    }
}
