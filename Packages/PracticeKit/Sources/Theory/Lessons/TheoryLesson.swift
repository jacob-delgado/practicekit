/// One lesson on the Theory page (docs/design.md, *Theory and cards*). The
/// lessons are one path, the Keys chapter then the Modes chapter, which a
/// person marks done lesson by lesson; the Modes lessons are told on the
/// home the page shows.
public struct TheoryLesson: Hashable, Sendable, Identifiable {
    /// Which chapter a lesson is in, named as it is kept.
    public enum Chapter: String, Hashable, Sendable, CaseIterable, Identifiable {
        /// The circle of fifths and the keys.
        case keys
        /// The seven modes.
        case modes

        /// The chapter itself.
        public var id: Self { self }
    }

    /// Where a person is with a lesson.
    public enum Status: Hashable, Sendable {
        /// Marked done.
        case done
        /// The first lesson along the path not yet done.
        case next
        /// Neither.
        case notStarted
    }

    /// What a lesson's button plays.
    public enum Sound: Hashable, Sendable {
        /// Home's major or minor, then the mode, over a drone; the button
        /// shows the mode.
        case comparison(ModalScale)
        /// The mode's backing chords, looping; the button shows the mode.
        case chords(ModalScale)
        /// Notes plucked one after another, as MIDI note numbers: a
        /// fifth, then a major third, on the low E string.
        case melody([Int])
        /// Scales, as MIDI note numbers from home up to its octave, one
        /// after another, each over a drone on its own home: a major
        /// key's notes over its home, then over its relative minor's.
        case overDrones([[Int]])
    }

    /// A lesson's button: what it says and what it plays.
    public struct Hear: Hashable, Sendable {
        /// "Hear G Major, Then G Mixolydian".
        public let label: String
        /// What it plays.
        public let sound: Sound
    }

    /// What a lesson draws beside its text.
    public enum Figure: Hashable, Sendable {
        /// The natural notes on the neck, E–F and B–C marked
        /// (``NaturalNotes``).
        case naturalNotes
        /// The major scale up one string, numbered, its steps between
        /// (``MajorScaleSteps``).
        case majorScaleSteps
    }

    /// Stable whatever the home, for the journal: "modes.mixolydian".
    public let id: String
    /// Its chapter.
    public let chapter: Chapter
    /// "Mixolydian: major with a flat 7th".
    public let title: String
    /// What the lesson says.
    public let text: String
    /// Its button, if it has one.
    public let hear: Hear?
    /// What it draws, if anything.
    public var figure: Figure?

    /// The lesson the page names as next on `chapter`'s view, the IDs in
    /// `done` marked done, the modes told on `home`: on Keys the path's
    /// first not done, on Modes the Modes chapter's; none once all are.
    public static func next(
        showing chapter: Chapter, done: Set<String>, home: PitchClass
    ) -> TheoryLesson? {
        let lessons = chapter == .modes ? modes(home: home) : keys + modes(home: home)
        return lessons.first { !done.contains($0.id) }
    }

    /// `lesson`'s status, given the IDs of the lessons marked done.
    public static func status(of lesson: TheoryLesson, done: Set<String>) -> Status {
        if done.contains(lesson.id) { return .done }
        let next = (keys + modes(home: PitchClass(0))).first { !done.contains($0.id) }
        return next?.id == lesson.id ? .next : .notStarted
    }
}
