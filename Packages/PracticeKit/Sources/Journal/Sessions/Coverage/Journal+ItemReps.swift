import Foundation
import PracticeVocabulary

extension Journal {
    /// The reps of `session`, in order, in stretches played back to back,
    /// with what they worked on: a song, a part, a scale or a chord change;
    /// nil for a step on no one item. In a step on the song, a stretch over
    /// one of its sections is that section's, and one over a plain loop or
    /// to the click alone is left out, being neither the song's nor a
    /// section's.
    public func itemReps(
        of session: PracticeSession
    ) -> [(item: PracticeItem?, reps: [RepRecord])] {
        stretches(in: [session]).filter(\.countTowardAnItem).map { ($0.item, $0.reps) }
    }
}

extension CoveredReps {
    /// Whether they count toward what they worked on (``item``): all but
    /// reps over a plain loop or to the click alone, being neither the
    /// song's nor a section's.
    public var countTowardAnItem: Bool {
        switch coverage {
        case .loop, .clickAlone: false
        case .wholeSong, .section, nil: true
        }
    }

    /// What they worked on: the section of the song they covered, else
    /// their step's song, part, scale or chord change; nil for a step on
    /// no one item.
    public var item: PracticeItem? {
        if case .section(let id, _) = coverage { return .section(id: id) }
        return step.item
    }
}
