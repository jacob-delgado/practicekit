import Coaching
import Journal
import Practice
import PracticeVocabulary

extension Journal {
    /// The reps of `session`, in order, in stretches played back to back,
    /// with what they worked on: a song, a part, a scale or a chord change;
    /// nil for a step on no one item. In a step on the song, a stretch over
    /// one of its sections is that section's, and one over a plain loop or
    /// to the click alone is left out, being neither the song's nor a
    /// section's.
    func itemReps(of session: PracticeSession) -> [(item: PracticeItem?, reps: [RepRecord])] {
        stretches(in: [session]).compactMap { group in
            switch group.coverage {
            case .section(let id, _):
                return (.section(id: id), group.reps)
            case .loop, .clickAlone:
                return nil
            case .wholeSong, nil:
                return (group.step.item, group.reps)
            }
        }
    }
}
