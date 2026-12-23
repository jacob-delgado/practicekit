import Accessibility
import Foundation
import Journal
import Observation
import os

/// The update of the practice history of whoever practices, for this
/// build: when an earlier build worked out what PracticeKit keeps of their
/// practice another way (``Journal/derivedFactsAreCurrent(for:)``), it is
/// worked out afresh (``Journal/rebuildDerivedFacts(for:sessionsASlice:between:progress:)``)
/// as they're chosen, and each page that reads it shows how far the
/// update has come, or that it failed, with Try Again, until it ends.
///
/// One for the app, as who's practicing is, and a part in every switch:
/// it stops the update of the person switched from as the switch closes
/// what is open for them, and begins one for the person chosen as it
/// builds. Every write of an update stands on its own, so one stopped
/// leaves nothing its next run from the beginning can't finish. Removing
/// a person stops theirs in the journal, and the host stops it before it
/// opens the journal afresh for another library.
@MainActor
@Observable
final class PracticeHistoryUpdate: PersonSwitchParticipant {
    /// Where the update of the person practicing is; nil while their
    /// practice history reads as it is.
    private(set) var state: DerivedFacts.State?
    /// Whether the update was begun again by Try Again since the person
    /// was chosen: a failure then says trying again didn't work.
    private(set) var triedAgain = false
    @ObservationIgnored private let journal: Journal
    /// Whose practice history is updated: whoever practices.
    @ObservationIgnored private var person: Person?
    /// The update under way, as a task of its own: a page's read stops
    /// with its page, and the update goes on whatever page shows.
    @ObservationIgnored private var running: Task<Void, Never>?
    /// Goes up as each update stops, so one that ends after it was
    /// stopped says nothing of the next.
    @ObservationIgnored private var attempt = 0

    private static let log = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "PracticeKit", category: "PracticeHistory")

    /// The update of the practice history kept in `journal`.
    init(journal: Journal) {
        self.journal = journal
    }

    func take(_ stage: PersonSwitch.Stage, toward person: Person?) {
        switch stage {
        case .stopping, .saving:
            break
        case .closing:
            stop()
        case .building:
            self.person = person
            triedAgain = false
            update()
        }
    }

    /// Try Again, once the update failed: updates it again, from the
    /// beginning.
    func tryAgain() {
        triedAgain = true
        update()
    }

    /// Updates the practice history of whoever practices, from the
    /// beginning, if an earlier build kept it: as they're chosen, and by
    /// Try Again.
    func update() {
        stop()
        guard let person, !journal.derivedFactsAreCurrent(for: person) else {
            state = nil
            return
        }
        let attempt = attempt
        state = .rebuilding(DerivedFacts.Progress(done: 0, of: 0))
        running = Task { [weak self, journal] in
            do {
                try await journal.rebuildDerivedFacts(for: person, between: Self.between) {
                    self?.say(.rebuilding($0), at: attempt)
                }
                self?.say(nil, at: attempt)
            } catch is CancellationError {
                // Stopped by a switch, which begins again for whoever is
                // chosen, or by the person's removal.
            } catch {
                Self.log.error(
                    "The practice history wasn't updated: \(String(describing: error), privacy: .private)"
                )
                self?.say(.failed, at: attempt)
            }
        }
    }

    /// Stops the update under way, if one is: no write of it comes after.
    func stop() {
        running?.cancel()
        running = nil
        attempt += 1
    }

    /// Shows `state` if it is the word of the update under way, and
    /// tells VoiceOver once it ends or fails: the page changes silently,
    /// and the person may be on a page that doesn't wait for it.
    private func say(_ state: DerivedFacts.State?, at attempt: Int) {
        guard attempt == self.attempt else { return }
        self.state = state
        guard let ending = Self.announcement(of: state) else { return }
        AccessibilityNotification.Announcement(ending).post()
    }

    /// What VoiceOver is told as the update reaches `state`: its end, or
    /// its failure; nothing as it goes on.
    private static func announcement(of state: DerivedFacts.State?) -> String? {
        switch state {
        case nil: "Your practice history is updated."
        case .failed: "Can't update your practice history. Nothing you've practiced is lost."
        case .rebuilding: nil
        }
    }

    /// What an update runs between its writes: anything else the main
    /// actor has to do, or what a UI test asks for.
    private static var between: @MainActor () async throws -> Void {
        #if DEBUG
            UITestJournal.betweenPracticeHistoryWrites
        #else
            { await Task.yield() }
        #endif
    }

    #if DEBUG
        /// Shows `state`, for a preview, updating nothing.
        func previewing(_ state: DerivedFacts.State?) -> Self {
            self.state = state
            return self
        }
    #endif
}
