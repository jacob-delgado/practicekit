import Library
import Pipeline
import SwiftUI

/// While the person practicing allows it, looks up the library's missing
/// cover art in the background and shows it as it arrives. Turning it off
/// stops the lookup at once.
struct FindsCoverArt: ViewModifier {
    let library: LibraryModel
    let allowed: Bool

    func body(content: Content) -> some View {
        content.task(id: Round(allowed: allowed, songs: library.songs.count)) {
            // Never online under UI test.
            guard allowed, ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_LIBRARY"] == nil
            else { return }
            // In the song's turn, as a cover chosen is written, so one
            // chosen while the lookup asks is never replaced.
            let chosen = ChosenArtwork(library: library.location)
            await library.findMissingCoverArt(
                using: CoverArtFinder(lookup: .practiceKit) { cover, song in
                    try await chosen.keepFound(cover, of: song.id)
                })
        }
    }

    /// What starts a new round: the choice changing, or songs coming or
    /// going (artwork arriving doesn't).
    private struct Round: Equatable {
        let allowed: Bool
        let songs: Int
    }
}

extension CoverArtLookup {
    /// The lookup PracticeKit makes: the app and its home page in the
    /// User-Agent, and nothing about the person.
    static var practiceKit: CoverArtLookup {
        CoverArtLookup(userAgent: LyricsLookup.userAgent)
    }
}
