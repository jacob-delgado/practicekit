import Foundation

/// The songs' files chosen in the Open panel to import.
public enum ChosenSongFiles {
    /// What the Open panel gave: its files, and what to say when it gave
    /// none, as it couldn't open them.
    public struct Taken: Equatable, Sendable {
        /// The files chosen, in the panel's order.
        public let files: [URL]
        /// Why none were taken, and what to do; nil when the panel gave
        /// them.
        public let sentence: String?
    }

    /// Takes what the Open panel answered: the files chosen, or, when it
    /// failed, a sentence saying so, with what to do, never the error's
    /// own text.
    public static func taken(_ answer: Result<[URL], any Error>) -> Taken {
        switch answer {
        case .success(let files): Taken(files: files, sentence: nil)
        case .failure: Taken(files: [], sentence: notOpened)
        }
    }

    /// What the window says when the Open panel couldn't open the files
    /// chosen, and the two ways in again: its alert's Choose Again…, or a
    /// drag onto the window.
    private static let notOpened =
        "The files you chose couldn't be opened. Choose them again, or drag them onto this window."
}
