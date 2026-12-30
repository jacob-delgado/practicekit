import Foundation

/// Leaving the library, by quitting or choosing another, while a save
/// that failed waits for Try Again.
extension LibraryProblems {
    /// What leaves the library behind, and with it what failed to save.
    public enum Leaving: Sendable {
        /// Quitting PracticeKit.
        case quitting
        /// Choosing another library folder, whose notice starts afresh.
        case choosingAnotherLibrary

        /// "If you quit now".
        var ifNow: String {
            switch self {
            case .quitting: "If you quit now"
            case .choosingAnotherLibrary: "If you choose another library now"
            }
        }
    }

    /// Whether leaving the library now would lose a change: a save that
    /// failed and waits for Try Again, anyone's, or one begun again that
    /// hasn't begun yet. A read that failed loses nothing, as the next
    /// launch reads again; nor does a change refused and not made, or work
    /// that isn't a save, which Try Again would only begin again.
    public var wouldLoseSaves: Bool { !unsaved.isEmpty }

    /// The saves that failed, and those begun again that haven't begun:
    /// one whose caller has gone never will, and stays lost, never
    /// unsaid.
    private var unsaved: [Failed] {
        failed.filter(\.isFailedSave)
            + begunAgainSaves.sorted { $0.firstFailed < $1.firstFailed }
    }

    /// Tries every save that failed again, anyone's, put away or not, as
    /// leaving does before it asks: one that fails again is said again,
    /// beginning "Still", as the question names it, or waits on for its
    /// owner. One its caller begins again (a long write) is begun, as Try
    /// Again begins it, and ends later: leaving waits for the journal's
    /// long writes before it asks. Returns whether nothing would be lost
    /// now.
    public func saveBeforeLeaving() -> Bool {
        let unsaved = failed.filter(\.isFailedSave)
        failed.removeAll(where: \.isFailedSave)
        var worked = false
        for item in unsaved {
            guard case .atOnce(let work) = item.work else {
                if case .begunAgain(let begin) = item.work { beginAgain(item, begin) }
                continue
            }
            if attempt(item.problem, work, retrying: item) {
                worked = true
            } else if item.hearing == .waitsForOwner,
                let again = failed.firstIndex(where: { $0.id == item.id })
            {
                failed[again].hearing = .waitsForOwner
            }
        }
        if worked { retriesThatWorked += 1 }
        return !wouldLoseSaves
    }

    /// The saves that failed, which `leaving` now would lose, and what to
    /// do: "Still couldn't save Harbor Road's tuning and your goal. If you
    /// quit now, these changes are lost. Check…", each by the failure it
    /// is, kept through every try. Nil with none.
    public func lost(by leaving: Leaving) -> LeavingQuestion.Lost? {
        let unsaved = unsaved
        guard !unsaved.isEmpty else { return nil }
        let plain = unsaved.filter(\.isPlainSave)
        // A save that saved part of its work is said as the notice says it.
        let said =
            (plain.isEmpty ? [] : [sentence(naming: plain)])
            + unsaved.filter { !$0.isPlainSave }.map { $0.sentence(practicing: practicing) }
        return LeavingQuestion.Lost(
            said.joined(separator: " ")
                + " \(leaving.ifNow), \(Self.whatIsLost(of: unsaved)). "
                + Failed.whatToDo(sharedBy: unsaved),
            ids: Set(unsaved.map(\.id)))
    }

    /// What leaving loses of `unsaved`: the song as it was, when each is a
    /// song's, as a song is what the person sees again.
    private static func whatIsLost(of unsaved: [Failed]) -> String {
        let these = unsaved.count == 1 ? "this change" : "these changes"
        let songs = unsaved.compactMap(\.problem.songPart?.song)
        guard songs.count == unsaved.count else {
            return unsaved.count == 1 ? "the change is lost" : "these changes are lost"
        }
        var named: [String] = []
        for song in songs where !named.contains(song) { named.append(song) }
        return named.count == 1
            ? "\(named[0]) opens next time as it was before \(these)"
            : "\(named.formatted(.list(type: .and))) open next time as they were before \(these)"
    }
}
