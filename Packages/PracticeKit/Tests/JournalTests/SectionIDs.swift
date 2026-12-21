import Foundation
import PracticeVocabulary

/// Sections' identities for tests, the same each run, numbered in the
/// order of their names, so a tie between two sections, which goes to
/// the identity first, goes the same way every time.
extension SectionID {
    static let aChorus = fixed(1)
    static let aChorus2 = fixed(2)
    static let aSolo = fixed(3)
    static let aVerse = fixed(4)
    static let cBridge = fixed(5)
    static let cSolo = fixed(6)
    static let chorus = fixed(7)

    /// The identity numbered `number`.
    private static func fixed(_ number: UInt8) -> SectionID {
        SectionID(UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, number)))
    }
}
