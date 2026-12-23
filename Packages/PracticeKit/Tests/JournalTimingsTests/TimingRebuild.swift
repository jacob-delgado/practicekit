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
    /// from scratch read back to the start of his history, are counted
    /// on a slice of days at a time.
    static func rebuild(_ scene: Scene, said: String = "") -> [Screen] {
        [
            Screen(name: "Updating the practice history\(said)", scene: scene, rowsRead: nil) {
                try await $0.rebuild()
            }
        ]
    }

    /// The person's fingerprint forgotten, as an earlier build's folds
    /// would leave it, then every derived row of theirs written afresh,
    /// each write a turn.
    func rebuild() async throws -> Turns {
        try journal.forgetDerivedFactsFingerprint(of: person)
        return try await turns { between in
            try await journal.rebuildDerivedFacts(for: person, between: between)
        }
    }
}
