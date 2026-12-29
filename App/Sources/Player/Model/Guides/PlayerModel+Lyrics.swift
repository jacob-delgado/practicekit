import Foundation
import Library
import PracticeVocabulary
import Synchronization

/// The song's lyrics, from the player's side: the line sung now, and
/// lookups of the song as LRCLIB is asked for it.
extension PlayerModel {
    /// The line being sung now, when the lyrics are timed: kept in
    /// ``place``, so a view reading it is drawn again as the next line
    /// starts, not as the position moves.
    var lyricsLine: Int? { place.lyricsLine }

    /// Looks the song's lyrics up on its own when the person allows
    /// lookups and the song has none (``LyricsLane/lookUpMissing(_:allowed:)``).
    func lookUpMissingLyrics(allowed: Bool) async {
        await lyricsLane.lookUpMissing(lookupSong, allowed: allowed)
    }

    /// Asks LRCLIB for the song's lyrics when the person asks (Look Up
    /// Lyrics).
    func lookUpLyrics(using lookup: LyricsLookup) async {
        await lyricsLane.lookUp(lookupSong, using: lookup)
    }

    /// The song as LRCLIB is asked for it; nil when its artist, which
    /// LRCLIB needs, is unknown.
    private var lookupSong: LyricsLookup.Song? {
        guard let artist = song.facts.artist else { return nil }
        return LyricsLookup.Song(
            title: song.facts.title, artist: artist, album: song.facts.album,
            duration: durationSeconds > 0 ? durationSeconds : nil)
    }
}

extension LyricsLookup {
    /// The lookup PracticeKit makes: the app and its home page in the
    /// User-Agent, as LRCLIB asks, and nothing about the person.
    /// Under UI test, answers with the test's lyrics and never goes online:
    /// every lookup after the first with its later lyrics, when it gives
    /// them, so it can tell one lookup's from another's.
    static var practiceKit: LyricsLookup {
        let environment = ProcessInfo.processInfo.environment
        if let canned = environment["PRACTICEKIT_UI_TEST_LYRICS"] {
            let later = environment["PRACTICEKIT_UI_TEST_LATER_LYRICS"] ?? canned
            return LyricsLookup(userAgent: "PracticeKit UI test") { request in
                let isFirst = uiTestLookupsAnswered.withLock { answered in
                    answered += 1
                    return answered == 1
                }
                let lyrics = isFirst ? canned : later
                let body = try JSONSerialization.data(withJSONObject: ["syncedLyrics": lyrics])
                let response = HTTPURLResponse(
                    url: request.url ?? URL(filePath: "/"), statusCode: 200, httpVersion: nil,
                    headerFields: nil)
                return (body, response ?? URLResponse())
            }
        }
        return LyricsLookup(userAgent: userAgent)
    }

    /// How many lookups a UI test's lyrics have answered.
    private static let uiTestLookupsAnswered = Mutex(0)

    /// How PracticeKit names itself to the services it asks: its name,
    /// version and home page, nothing about the person.
    static var userAgent: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
        return
            "PracticeKit/\(version as? String ?? "0") (https://github.com/jacob-delgado/practicekit)"
    }
}
