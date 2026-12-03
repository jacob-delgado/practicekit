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
    public var id = UUID()
    /// The name shown in the person menu.
    public var name = ""
    /// The role, stored as its raw value so sync can carry it.
    public var roleValue = Role.student.rawValue
    /// The avatar color, one of ``colors``.
    public var color = "blue"
    /// When the person was added.
    public var createdAt = Date.now
    /// Their sessions; removed with them.
    @Relationship(deleteRule: .cascade, inverse: \PracticeSession.person)
    public var sessions: [PracticeSession]? = []
    /// Their goals; removed with them.
    @Relationship(deleteRule: .cascade, inverse: \Goal.person)
    public var goals: [Goal]? = []
    /// Where they are with each song; removed with them.
    @Relationship(deleteRule: .cascade, inverse: \SongProgress.person)
    public var songProgress: [SongProgress]? = []
    /// Their time just playing; removed with them.
    @Relationship(deleteRule: .cascade, inverse: \PlayTime.person)
    public var playTimes: [PlayTime]? = []

    /// A person called `name` in `role`.
    public init(name: String, role: Role, color: String) {
        self.name = name
        roleValue = role.rawValue
        self.color = color
    }

    /// The role; an unknown stored value reads as a student, who sees least.
    public var role: Role {
        get { Role(rawValue: roleValue) ?? .student }
        set { roleValue = newValue.rawValue }
    }
}
