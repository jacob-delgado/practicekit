import Journal

extension TakeRows {
    /// Reports a take's row the journal refused for what the app rules
    /// out (``TakeRows/Outcome/refused(_:)``): never the person's to hear,
    /// as no sentence of theirs would be true.
    static func report(_ refusal: Journal.Failure) {
        Mistake.report("The journal refused a take's row the app rules out: \(refusal)")
    }
}

/// A take's sound saved into its song's folder as the folder went to the
/// Trash, its row refused for a song no longer in the library: the take
/// went with the song, unlisted.
struct TakeGoneWithItsSong: Error {}
