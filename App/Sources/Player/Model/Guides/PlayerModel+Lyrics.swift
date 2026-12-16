import Foundation
import Library
import Synchronization

/// The song's lyrics: imported from an .lrc file, or looked up in LRCLIB
/// when the person asks or allows it, and kept beside the song.
extension PlayerModel {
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
    /// and the song has none: never over lyrics that couldn't be read,
    /// that the person removed, or whose save waits for Try Again, which
    /// its save would stand in for, before the lookup or since; nor those
    /// saved since the song opened (``keepLookedUp(_:)``); and quietly, as
    /// nobody asked: a song LRCLIB lacks, or a lookup that fails, raises
    /// no problem (Look Up Lyrics says why).
    func lookUpMissingLyrics(allowed: Bool) async {
        let file = SongLyrics.url(in: song.folder)
        guard allowed, lyrics == nil, lyricsProblem == nil, !isLookingUpLyrics,
            let asked = lookupSong, !SongLyrics.wereRemoved(in: song.folder),
            !reads.isUnread(file), !problems.isSaveWaiting(of: file)
        else { return }
        isLookingUpLyrics = true
        defer { isLookingUpLyrics = false }
        do {
            // Another window's lyrics may have started waiting for Try
            // Again during the lookup, or been removed.
            if let found = try await LyricsLookup.practiceKit.lyrics(for: asked),
                !problems.isSaveWaiting(of: file), !SongLyrics.wereRemoved(in: song.folder)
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

    /// The song as LRCLIB is asked for it; nil when its title or artist,
    /// which LRCLIB needs, is unknown.
    private var lookupSong: LyricsLookup.Song? {
        guard let title = song.info.title, let artist = song.info.artist else { return nil }
        return LyricsLookup.Song(
            title: title, artist: artist, album: song.info.album,
            duration: durationSeconds > 0 ? durationSeconds : nil)
    }

    /// Removes the song's lyrics.
    func removeLyrics() {
        do {
            try SongLyrics.remove(from: song.folder)
            lyrics = nil
        } catch {
            lyricsProblem = "The lyrics couldn't be removed from beside the song."
        }
    }

    /// Whether the lyrics may be changed: not while they couldn't be read,
    /// which is said, as a change would erase them (an .lrc the person
    /// corrected, say).
    private var mayChangeLyrics: Bool {
        reads.allowsChange(to: SongLyrics.url(in: song.folder), .isNotMade)
    }

    /// Keeps `found`, looked up while the song showed no lyrics, unless
    /// some are beside it now, which stand and show instead: imported
    /// meanwhile, or saved since it opened without them, by Try Again or
    /// in another window; never over a file that can't be read.
    private func keepLookedUp(_ found: SongLyrics) {
        guard lyrics == nil else { return }
        readLyrics()
        reads.sayUnread()
        guard lyrics == nil, !reads.isUnread(SongLyrics.url(in: song.folder)) else { return }
        keep(found)
    }

    /// Reads the lyrics kept beside the song, if any, through `reads`, so
    /// a file that can't be read is said and never written over.
    func readLyrics() {
        let (name, folder) = (song.name, song.folder)
        reads.read("\(name)'s lyrics", file: SongLyrics.url(in: folder)) { [weak self] in
            if let saved = try SongLyrics.load(from: folder) { self?.lyrics = saved }
        }
    }

    /// Keeps `found`, saved beside the song through the window's notice,
    /// which says a save that failed, with Try Again, so Quit asks before
    /// it is lost.
    private func keep(_ found: SongLyrics) {
        lyrics = found
        lyricsProblem = nil
        let folder = song.folder
        reads.save("lyrics", ofSong: song.name, file: SongLyrics.url(in: folder)) {
            try found.save(to: folder)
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
