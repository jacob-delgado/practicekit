import Accessibility
import AppKit
import Journal
import Library
import Observation
import SwiftUI

/// A person's lesson days as Today and the Journal change them, from the
/// Session menu, a calendar day's Control-click menu or a day's row: each
/// mark and unmark a step Edit › Undo and Redo take back and forth, and a
/// lesson with notes asked about before it's unmarked, as its notes go
/// with it (docs/design.md, *Journal*).
@MainActor
@Observable
final class LessonDayMarks {
    /// The lesson day whose unmarking waits for the person's answer, as
    /// its notes would be deleted; nil while nothing is asked.
    var unmarkAsked: UnmarkQuestion?
    @ObservationIgnored private let journal: Journal
    /// Whose lesson days they are: nil while nobody practices.
    @ObservationIgnored private let person: Person?
    @ObservationIgnored private let problems: PersonProblems
    @ObservationIgnored private let calendar: Calendar
    /// Edit › Undo and Redo, while the screen shows.
    @ObservationIgnored private let undo: UndoOffers
    /// Shows a change just saved, at once.
    @ObservationIgnored private let show: @MainActor (LessonDayChange) -> Void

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
    /// it now: a lesson with notes is asked about first.
    func toggle(_ date: Date) {
        let day = calendar.startOfDay(for: date)
        attempt(on: day) { [self] person in
            guard let lesson = try journal.lesson(on: day, for: person, calendar: calendar)
            else {
                try mark(day, for: person)
                return
            }
            if lesson.note.allSatisfy(\.isWhitespace) {
                try unmark(day, for: person, offeredAs: Self.unmarkName)
            } else {
                unmarkAsked = UnmarkQuestion(
                    day: day, isToday: calendar.isDateInToday(day),
                    isRated: lesson.feeling != nil)
            }
        }
    }

    /// Unmarks the lesson day `asked` about, as the person answered
    /// Unmark.
    func unmark(_ asked: UnmarkQuestion) {
        unmarkAsked = nil
        attempt(on: asked.day) { [self] person in
            try unmark(asked.day, for: person, offeredAs: Self.unmarkName)
        }
    }

    /// Marks `day`, the start of a day, unless it is a lesson day already:
    /// Undo unmarks it while it has no rating or note, and Redo marks it
    /// again.
    private func mark(_ day: Date, for person: Person) throws {
        guard let marked = try journal.markLesson(on: day, for: person, calendar: calendar)
        else { return }
        undo.offer(Self.markName) { [weak self] in
            self?.step(unmarking: marked, as: Self.markName)
        }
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
        unmarked(lesson, offeredAs: name)
    }

    /// Unmarks `lesson` while its day has it as a change here left it,
    /// as a rating or note given since, here or in another window, would
    /// go with it unasked: `name`'s Undo, or Redo, puts it back.
    private func unmark(
        _ lesson: LessonAsLeft, for person: Person, offeredAs name: String
    )
        throws
    {
        guard try journal.unmarkLesson(lesson, for: person) else {
            NSSound.beep()
            return
        }
        unmarked(lesson, offeredAs: name)
    }

    /// `lesson` just unmarked: `name`'s Undo, or Redo, puts it back.
    private func unmarked(_ lesson: LessonAsLeft, offeredAs name: String) {
        let day = lesson.day.start(in: calendar)
        undo.offer(name) { [weak self] in self?.step(puttingBack: lesson, as: name) }
        show(.unmarked(day))
        say("unmarked as a lesson day", of: day)
    }

    /// Puts `lesson` back as it was unmarked, unless its day was marked
    /// again since, which keeps what it has now: `name`'s Redo, or Undo,
    /// unmarks it again.
    private func putBack(
        _ lesson: LessonAsLeft, for person: Person, offeredAs name: String
    )
        throws
    {
        let day = lesson.day.start(in: calendar)
        guard try journal.putBack(lesson, for: person) else {
            NSSound.beep()
            return
        }
        undo.offer(name) { [weak self] in self?.step(unmarking: lesson, as: name) }
        show(.putBack(day, feeling: lesson.feeling, note: lesson.note))
        say("put back as a lesson day", of: day)
    }

    /// Edit › Undo or Redo unmarking `lesson`, offered as `name`.
    private func step(unmarking lesson: LessonAsLeft, as name: String) {
        let day = lesson.day.start(in: calendar)
        attempt(on: day) { [self] person in try unmark(lesson, for: person, offeredAs: name) }
    }

    /// Edit › Undo or Redo putting `lesson` back, offered as `name`.
    private func step(puttingBack lesson: LessonAsLeft, as name: String) {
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

/// A lesson day whose unmarking is asked about: its notes would go, and
/// its rating if it has one.
struct UnmarkQuestion: Equatable {
    /// The start of the day.
    let day: Date
    let isToday: Bool
    let isRated: Bool

    /// The alert's buttons: Unmark, destructive, and Cancel, the default.
    static let unmark = "Unmark"
    static let cancel = "Cancel"

    /// The question, naming the day, as on Today or from a calendar day's
    /// Control-click no open day shows which it is: "Unmark December 12
    /// as a lesson day?"
    var title: String {
        let name = isToday ? "today" : day.formatted(.dateTime.month(.wide).day())
        return "Unmark \(name) as a lesson day?"
    }

    /// What unmarking deletes, in the words of the field it was written
    /// in, "Lesson notes".
    var message: String {
        isRated
            ? "Its rating and lesson notes will be deleted." : "Its lesson notes will be deleted."
    }
}

/// Asks before a lesson day with notes is unmarked, wherever it was
/// unmarked from: Unmark, destructive, or Cancel, the default, as Return
/// shouldn't delete what the teacher asked for.
struct AsksBeforeUnmarkingALesson: ViewModifier {
    @Bindable var marks: LessonDayMarks
    /// The last question's title, kept as the alert closes, so it never
    /// goes blank as it slides away.
    @State private var shownTitle = ""

    func body(content: Content) -> some View {
        content.alert(
            marks.unmarkAsked?.title ?? shownTitle, isPresented: isAsking,
            presenting: marks.unmarkAsked
        ) { asked in
            // The question handed here, not the one the model holds, which
            // the alert's closing clears.
            Button(UnmarkQuestion.unmark, role: .destructive) { marks.unmark(asked) }
            Button(UnmarkQuestion.cancel, role: .cancel) {}
                .keyboardShortcut(.defaultAction)
        } message: { asked in
            Text(asked.message)
        }
        .onChange(of: marks.unmarkAsked) { _, asked in
            if let asked { shownTitle = asked.title }
        }
    }

    /// Whether the question shows; answered, it asks no more.
    private var isAsking: Binding<Bool> {
        Binding(
            get: { marks.unmarkAsked != nil },
            set: { if !$0 { marks.unmarkAsked = nil } })
    }
}

#if DEBUG
    /// The question about a lesson day, as its alert shows it.
    @MainActor
    private func words(_ asked: UnmarkQuestion) -> some View {
        AlertWords(
            title: asked.title, message: asked.message,
            buttons: [UnmarkQuestion.cancel, UnmarkQuestion.unmark],
            destructive: UnmarkQuestion.unmark)
    }

    #Preview("Unmarking today's lesson with a note") {
        words(UnmarkQuestion(day: .now, isToday: true, isRated: false))
    }

    #Preview("Unmarking another day's lesson rated, with a note") {
        words(UnmarkQuestion(day: .now - 17 * 86_400, isToday: false, isRated: true))
    }
#endif
