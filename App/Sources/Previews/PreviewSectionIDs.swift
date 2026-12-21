#if DEBUG
    import Foundation
    import PracticeVocabulary

    /// Sections' identities for previews, named for the part each stands
    /// for, so a preview's line, run or goal can name the same section
    /// twice.
    extension SectionID {
        static let intro = SectionID()
        static let verse = SectionID()
        static let chorus = SectionID()
        static let chorus1 = SectionID()
        static let chorus2 = SectionID()
        static let lastChorus = SectionID()
        static let bridge = SectionID()
        static let solo = SectionID()
    }
#endif
