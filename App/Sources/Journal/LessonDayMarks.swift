import Accessibility
import AppKit
import Journal
import Library

/// A person's lesson days as Today and the Journal change them, from the
/// Session menu, a calendar day's Control-click menu or a day's row: each
/// mark and unmark a step Edit › Undo and Redo take back and forth
/// (docs/design.md, *Journal*).
@MainActor
final class LessonDayMarks {
    private let journal: Journal
    /// Whose lesson days they are: nil while nobody practices.
    private let person: Person?
    private let problems: PersonProblems
    private let calendar: Calendar
    /// Edit › Undo and Redo, while the screen shows.
    private let undo: UndoOffers
    /// Shows a change just saved, at once.
    private let show: @MainActor (LessonDayChange) -> Void

    /// What Edit › Undo and Redo call marking and unmarking a lesson day.
    static let markName = "Mark Lesson Day"
    static let unmarkName = "Unmark Lesson Day"

    /// `person`'s lesson days in `journal`, by days of `calendar`: each
    /// change offered to `undo`, shown by `show`, and said by `problems`
    /// if it can't be saved.
    init(
        for person: Person?, journal: Journal, problems: PersonProblems, calendar: Calendar,
        undo: UndoOffers, show: @escaping @MainActor (LessonDayChange) -> Void
    ) {
        self.person = person
        self.journal = journal
        self.problems = problems
        self.calendar = calendar
        self.undo = undo
        self.show = show
    }

    /// Marks `date`'s day a lesson day, or unmarks it, as the journal has
    /// it now.
    func toggle(_ date: Date) {
        let day = calendar.startOfDay(for: date)
        attempt(on: day) { [self] person in
            if try journal.lesson(on: day, for: person, calendar: calendar) == nil {
                try mark(day, for: person)
            } else {
                try unmark(day, for: person, offeredAs: Self.unmarkName)
            }
        }
    }

    /// Marks `day`, the start of a day, unless it is a lesson day already:
    /// Undo unmarks it, a rating and note given since going with it, and
    /// Redo puts them back.
    private func mark(_ day: Date, for person: Person) throws {
        guard try journal.markLesson(on: day, for: person, calendar: calendar) else { return }
        undo.offer(Self.markName) { [weak self] in self?.step(unmarking: day, as: Self.markName) }
        show(.marked(day))
        say("marked as a lesson day", of: day)
    }

    /// Unmarks `day`, the start of a day: `name`'s Undo, or Redo, puts its
    /// lesson back as it was.
    private func unmark(_ day: Date, for person: Person, offeredAs name: String) throws {
        guard let lesson = try journal.unmarkLesson(on: day, for: person, calendar: calendar)
        else {
            // Unmarked already, in another window: nothing to step back.
            NSSound.beep()
            return
        }
        undo.offer(name) { [weak self] in self?.step(puttingBack: lesson, as: name) }
        show(.unmarked(day))
        say("unmarked as a lesson day", of: day)
    }

    /// Puts `lesson` back as it was unmarked, unless its day was marked
    /// again since, which keeps what it has now: `name`'s Redo, or Undo,
    /// unmarks it again.
    private func putBack(
        _ lesson: UnmarkedLesson, for person: Person, offeredAs name: String
    )
        throws
    {
        let day = lesson.day.start(in: calendar)
        guard try journal.putBack(lesson, for: person) else {
            NSSound.beep()
            return
        }
        undo.offer(name) { [weak self] in self?.step(unmarking: day, as: name) }
        show(.putBack(day, feeling: lesson.feeling, note: lesson.note))
        say("put back as a lesson day", of: day)
    }

    /// Edit › Undo or Redo unmarking `day`, offered as `name`.
    private func step(unmarking day: Date, as name: String) {
        attempt(on: day) { [self] person in try unmark(day, for: person, offeredAs: name) }
    }

    /// Edit › Undo or Redo putting `lesson` back, offered as `name`.
    private func step(puttingBack lesson: UnmarkedLesson, as name: String) {
        let day = lesson.day.start(in: calendar)
        attempt(on: day) { [self] person in try putBack(lesson, for: person, offeredAs: name) }
    }

    /// Runs `work` for the person, saying it if `day`'s lesson day can't
    /// be saved; nothing while nobody practices.
    private func attempt(on day: Date, _ work: @escaping @MainActor (Person) throws -> Void) {
        guard let person else { return }
        problems.attempt(.notSaved("the lesson day", of: day)) { try work(person) }
    }

    /// Says to VoiceOver what became of `day`: "December 12 marked as a
    /// lesson day", as nothing on screen moves to say it.
    private func say(_ what: String, of day: Date) {
        let name =
            calendar.isDateInToday(day) ? "Today" : day.formatted(.dateTime.month(.wide).day())
        AccessibilityNotification.Announcement("\(name) \(what)").post()
    }
}

/// A change to a lesson day just saved, for a screen to show at once.
enum LessonDayChange {
    /// The day, at its start, marked a lesson day.
    case marked(Date)
    /// The day, at its start, no longer a lesson day: its rating and note
    /// went with it.
    case unmarked(Date)
    /// The day, at its start, its lesson put back as it was unmarked: how
    /// it felt and its note.
    case putBack(Date, feeling: PracticeSession.Feeling?, note: String)
}
