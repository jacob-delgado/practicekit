import Foundation
import Journal
import Library
import Observation

/// The window's Share Practice Report sheet, and whose report it makes:
/// one object per window, published to the File menu. (A closure published
/// instead changed on every redraw, so the menu and the window redrew each
/// other without end.)
@MainActor
@Observable
final class ReportSharing {
    /// Whose report the open sheet makes, nil while it's closed. A switch
    /// to someone else closes it, so it never saves under someone else's
    /// name with this person's notes, or sends someone else's notes
    /// without asking which to keep private.
    var person: Person?
    /// UI tests only: write this week's report and open it for review,
    /// since a test can't drive the file panel that opens one.
    var reviewsThisWeek = false
    /// UI tests only: open a copy of this week's report for review, as
    /// from another file, the way the file panel opens one.
    var reviewsThisWeekFromACopy = false
    @ObservationIgnored private let practicing: Person?
    /// The person's problems, which say how a report's write ended once
    /// the sheet that began it is gone.
    @ObservationIgnored private let problems: PersonProblems

    /// The sheet for `practicing`'s report, nil while nobody practices,
    /// what it can't say itself said with `problems`.
    init(for practicing: Person?, problems: PersonProblems) {
        self.practicing = practicing
        self.problems = problems
    }

    /// Opens the sheet on the report of the person it's for.
    func open() {
        person = practicing
    }

    /// Whether the sheet still shows `person`'s report: a switch of who's
    /// practicing closes it, while a write it began goes on.
    func isShowing(_ person: Person) -> Bool {
        self.person?.id == person.id
    }

    /// Says in the window's banner that `person`'s report, made to share,
    /// wasn't shared: the sheet whose picker would offer it closed as
    /// someone else was chosen, and another's notes are no one else's to
    /// send.
    func shareDropped(of person: Person) {
        problems.library.tell(
            "\(person.name)'s practice report wasn't shared, as someone else was chosen while it was being made. To share it, choose \(person.name) in File › Who's Practicing, then choose File › Share Practice Report… and click Share… there.",
            showing: [])
    }

    /// Says in the window's banner that `draft` couldn't be saved at
    /// `url`, its sheet having closed meanwhile; Try Again saves it again.
    func saveFailed(_ draft: ReportDraft, at url: URL, with error: any Error) {
        Self.say(draft, at: url, failedWith: error, to: problems)
    }

    /// Says `draft`'s save at `url` failed with `error`, to `problems`,
    /// which outlive this sheet's person: Try Again writes it again,
    /// away from the main actor, and says it again if that fails too.
    private static func say(
        _ draft: ReportDraft, at url: URL, failedWith error: any Error, to problems: PersonProblems
    ) {
        problems.say(.notSaved("your practice report"), as: UUID(), failedWith: error) {
            Task {
                do {
                    try await draft.write(to: url)
                } catch {
                    say(draft, at: url, failedWith: error, to: problems)
                }
            }
        }
    }
}
