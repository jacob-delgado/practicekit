import Foundation
@_spi(DerivedFactsTesting) import Journal

/// The rebuild of a person's derived rows, as the app runs it when they
/// are chosen and an earlier build's folds built them
/// (`Journal.rebuildDerivedFacts(for:)`): a write a turn, from start to
/// finish.
extension TimingScreens {
    /// The rebuild timed, for `scene`'s person, its row named with
    /// `said` after it: in all, and its longest turn. Sam's songs placed
    /// before the decade and never reviewed, which a count of reviews
    /// from scratch read back to the start of their history, are counted
    /// on a slice of days at a time.
    static func rebuild(_ scene: Scene, said: String = "") -> [Screen] {
        [
            Screen(name: "Updating the practice history\(said)", scene: scene) {
                try await $0.rebuild()
            }
        ]
    }

    /// The person's fingerprint forgotten, as an earlier build's folds
    /// would leave it, then every derived row of theirs written afresh,
    /// each write a turn. With `JOURNAL_TIMINGS_TURNS` set, prints each
    /// turn: its milliseconds and the parts it folded.
    func rebuild() async throws -> Turns {
        try journal.forgetDerivedFactsFingerprint(of: person)
        var done: [Int] = []
        let timed = try await turns { between in
            try await journal.rebuildDerivedFacts(
                for: person, between: between, progress: { done.append($0.done) })
        }
        if ProcessInfo.processInfo.environment["JOURNAL_TIMINGS_TURNS"] != nil {
            print("Turns of \(person.name): " + Self.said(timed, done: done))
        }
        return timed
    }

    /// Each of `turns`, "3: 21.4 ms, +12", with the sessions or quiz days
    /// it folded, by how far the rebuild said it had come after it
    /// (`done`; the last turn, which keeps the fingerprint, folds none).
    private static func said(_ turns: Turns, done: [Int]) -> String {
        var before = 0
        return turns.each.enumerated().map { index, milliseconds in
            let after = index < done.count ? done[index] : before
            defer { before = after }
            return "\(index + 1): \(String(format: "%.1f", milliseconds)) ms, +\(after - before)"
        }.joined(separator: "; ")
    }
}
