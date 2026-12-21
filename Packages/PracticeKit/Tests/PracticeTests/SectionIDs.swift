import Foundation
import PracticeVocabulary

/// Sections' identities for tests, the same each run, numbered in the
/// order of their names, so a tie between two sections, which goes to
/// the identity first, goes the same way every time.
extension SectionID {
    static let bridge = fixed(1)
    static let chorus = fixed(2)
    static let chorus2 = fixed(3)
    static let chorusA = fixed(4)
    static let chorusB = fixed(5)
    static let intro = fixed(6)
    static let outro = fixed(7)
    static let riff = fixed(8)
    static let verse = fixed(9)

    /// The identity numbered `number`.
    private static func fixed(_ number: UInt8) -> SectionID {
        SectionID(UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, number)))
    }
}
