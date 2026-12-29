import Foundation
import SwiftData

/// Someone who practices (or teaches) on this Mac. Each person has their own
/// journal; the song library is shared.
///
/// Shaped for iCloud sync later (docs/design.md, *Data model*): every
/// property has a default, nothing is unique, and the identity is a UUID.
@Model
public final class Person {
    /// What a person does here.
    public enum Role: String, CaseIterable, Sendable {
        /// Practices and keeps a journal.
        case student
        /// Reads every student's journal and comments on it.
        case teacher
    }

    /// The colors an avatar can be, named for the system colors they use.
    public static let colors = ["blue", "green", "orange", "pink", "purple", "teal"]

    /// The person's identity, stable across devices.
    public internal(set) var id = UUID()
    /// The name shown in the person menu.
    public internal(set) var name = ""
    /// The role, stored as its raw value so sync can carry it.
    var roleValue = Role.student.rawValue
    /// The avatar color, one of ``colors``.
    public internal(set) var color = "blue"
    /// When the person was added.
    public internal(set) var createdAt = Date.now
    /// When the person chose what to look up online; nil until asked.
    var lookupsChosenAt: Date?
    /// Whether missing cover art is looked up, once chosen.
    var coverArtLookup = false
    /// Whether lyrics are looked up, once chosen.
    var lyricsLookup = false
    /// The fingerprint of the folds their derived rows were built with
    /// (``Journal/derivedFactsFingerprint``); nil before they were ever
    /// built. Rows built with another are read only once rebuilt.
    var derivedFactsFingerprint: String?
    /// The day a long day's second sitting waits for them, as a
    /// ``DayNumber`` raw value; nil when none waits. Set with
    /// ``secondSittingMinutes``, or neither.
    var secondSittingDayValue: Int?
    /// The minutes of the long day whose second sitting waits; nil when
    /// none waits. A package seam for the face rule's test, which breaks
    /// it from another context.
    package var secondSittingMinutes: Int?

    /// A person called `name` in `role`.
    public init(name: String, role: Role, color: String) {
        self.name = name
        roleValue = role.rawValue
        self.color = color
    }

    /// The role; an unknown stored value reads as a student, who sees least.
    public internal(set) var role: Role {
        get { Role(rawValue: roleValue) ?? .student }
        set { roleValue = newValue.rawValue }
    }
}
