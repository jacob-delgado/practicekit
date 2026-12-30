import Foundation
import PracticeVocabulary

/// Sections' identities for tests, the same each run, numbered in the
/// order of their names, so a tie between two sections, which goes to
/// the identity first, goes the same way every time.
extension SectionID {
    static let chorus = fixed(1)
    static let hardBar = fixed(2)

    /// The identity numbered `number`.
    private static func fixed(_ number: UInt8) -> SectionID {
        SectionID(UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, number)))
    }
}
