import Library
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
            let finder = CoverArtFinder(lookup: .practiceKit)
            await finder.findMissing(in: library.songs, at: .now) { _ in
                await MainActor.run { library.reload() }
            }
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
