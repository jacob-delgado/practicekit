import Foundation
import Library
import PracticeVocabulary
import Synchronization

/// The song's lyrics: imported from an .lrc file, or looked up in LRCLIB
/// when the person asks or allows it, and kept in the journal for
/// everyone.
extension PlayerModel {
    /// The song's lyrics, if it has any and they were read.
    var lyrics: SongLyrics? { keptLyrics.value.flatMap(\.self) }

    /// The line being sung now, when the lyrics are timed.
    var lyricsLine: Int? { lyrics?.lineIndex(at: positionSeconds) }

    /// Reads lyrics from an .lrc (or plain text) file and keeps them.
    func importLyrics(from url: URL) {
        guard mayChangeLyrics else { return }
        let opened = url.startAccessingSecurityScopedResource()
        defer { if opened { url.stopAccessingSecurityScopedResource() } }
        let text: String
        do {
            text = try String(contentsOf: url, encoding: .utf8)
        } catch {
            lyricsProblem = "That file couldn't be read as text."
            return
        }
        let read = SongLyrics(lrc: text)
        guard !read.lines.isEmpty else {
            lyricsProblem = "That file has no lyrics in it."
            return
        }
        keep(read)
    }

    /// Looks the song's lyrics up on its own when the person allows lookups
    /// and the song has none: never over lyrics that couldn't be read, nor
    /// once the person removed them, before the lookup or since; nor over
    /// those kept since the song opened (``keepLookedUp(_:)``); and
    /// quietly, as nobody asked: a song LRCLIB lacks, or a lookup that
    /// fails, raises no problem (Look Up Lyrics says why).
    func lookUpMissingLyrics(allowed: Bool) async {
        guard allowed, mayChangeLyrics, lyrics == nil, lyricsProblem == nil,
            !isLookingUpLyrics, let asked = lookupSong, !lyricsWereRemoved()
        else { return }
        isLookingUpLyrics = true
        defer { isLookingUpLyrics = false }
        do {
            // Another window may have removed them during the lookup.
            if let found = try await LyricsLookup.practiceKit.lyrics(for: asked),
                !lyricsWereRemoved()
            {
                keepLookedUp(found)
            }
        } catch {
            return  // unasked, so unsaid; Look Up Lyrics says what went wrong
        }
    }

    /// Asks LRCLIB for the song's lyrics, by its title, artist, album and
    /// length, when the person asks (Look Up Lyrics).
    func lookUpLyrics(using lookup: LyricsLookup) async {
        guard mayChangeLyrics else { return }
        guard let asked = lookupSong else {
            lyricsProblem =
                "This song's file doesn't name its artist, so its lyrics can't be found."
            return
        }
        isLookingUpLyrics = true
        defer { isLookingUpLyrics = false }
        lyricsProblem = nil
        do {
            if let found = try await lookup.lyrics(for: asked) {
                keepLookedUp(found)
            } else {
                lyricsProblem = "LRCLIB has no lyrics for “\(asked.title)” by \(asked.artist)."
            }
        } catch LyricsLookup.Failure.busy {
            lyricsProblem = "LRCLIB is busy. Try again in a minute."
        } catch {
            lyricsProblem = "LRCLIB couldn't be reached. Check the internet connection."
        }
    }

    /// The song as LRCLIB is asked for it; nil when its artist, which
    /// LRCLIB needs, is unknown.
    private var lookupSong: LyricsLookup.Song? {
        guard let artist = song.facts.artist else { return nil }
        return LyricsLookup.Song(
            title: song.facts.title, artist: artist, album: song.facts.album,
            duration: durationSeconds > 0 ? durationSeconds : nil)
    }

    /// Removes the song's lyrics, for everyone, and marks them removed, so
    /// they aren't looked up again unasked.
    func removeLyrics() {
        let (journal, id) = (journal, song.id)
        problems.attempt(.notSaved("\(song.name)'s lyrics")) { [weak self] in
            try journal.removeLyrics(of: id)
            self?.keptLyrics = .read(nil)
        }
    }

    /// Whether the lyrics may be changed: once read, as a change made
    /// before would put the few shown in place of the song's.
    private var mayChangeLyrics: Bool { keptLyrics.isRead || readLyrics() }

    /// Whether the person removed the song's lyrics, as the journal keeps
    /// them; removed when that can't be read, which is said, so nothing is
    /// looked up over them.
    private func lyricsWereRemoved() -> Bool {
        var removed = true
        let (journal, id) = (journal, song.id)
        problems.attempt(.notRead("\(song.name)'s lyrics")) {
            removed = try journal.lyricsWereRemoved(of: id)
        }
        return removed
    }

    /// Keeps `found`, looked up while the song showed no lyrics, unless
    /// the journal has some now, which stand and show instead: imported
    /// meanwhile, or kept since it opened without them, in another window.
    private func keepLookedUp(_ found: SongLyrics) {
        guard lyrics == nil, readLyrics(), lyrics == nil else { return }
        keep(found)
    }

    /// Reads the song's lyrics from the journal; whether it could.
    @discardableResult
    func readLyrics() -> Bool {
        let (journal, id) = (journal, song.id)
        return problems.attempt(.notRead("\(song.name)'s lyrics")) { [weak self] in
            self?.keptLyrics = .read(try journal.lyrics(of: id))
        }
    }

    /// Keeps `found` as the song's lyrics, for everyone; a save that
    /// failed is said in the window's notice, with Try Again.
    private func keep(_ found: SongLyrics) {
        lyricsProblem = nil
        let (journal, id) = (journal, song.id)
        problems.attempt(.notSaved("\(song.name)'s lyrics")) { [weak self] in
            try journal.keepLyrics(found, of: id)
            self?.keptLyrics = .read(found)
        }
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
