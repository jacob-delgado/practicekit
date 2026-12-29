import Foundation
import PracticeVocabulary

extension Person {
    /// The minutes of the long day whose second sitting waits for them on
    /// `day`: its first sitting started, the second still to plan. Nil
    /// when none waits that day; one kept for another day waits no more.
    public func secondSitting(waitingOn day: DayNumber) -> Int? {
        guard secondSittingDayValue == day.rawValue else { return nil }
        return secondSittingMinutes
    }
}

extension Journal {
    /// Keeps `person`'s second sitting of a day of `dayMinutes` waiting on
    /// `day`, in place of any other: kept in the journal, it waits
    /// through a quit during the long break between the sittings.
    public func keepSecondSitting(
        ofADayOf dayMinutes: Int, for person: Person, on day: DayNumber
    ) throws {
        try write {
            person.secondSittingDayValue = day.rawValue
            person.secondSittingMinutes = dayMinutes
        }
    }

    /// Forgets the second sitting waiting for `person`: started, or a new
    /// length chosen for the day.
    public func forgetSecondSitting(of person: Person) throws {
        guard person.secondSittingDayValue != nil || person.secondSittingMinutes != nil else {
            return
        }
        try write {
            person.secondSittingDayValue = nil
            person.secondSittingMinutes = nil
        }
    }
}
