import Foundation
import Library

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
    /// and the song has none: never over lyrics that couldn't be read or
    /// that the person removed, and quietly, as nobody asked: a song LRCLIB
    /// lacks, or a lookup that fails, raises no problem (Look Up Lyrics
    /// says why).
    func lookUpMissingLyrics(allowed: Bool) async {
        guard allowed, lyrics == nil, lyricsProblem == nil, !isLookingUpLyrics,
            let asked = lookupSong, !SongLyrics.wereRemoved(in: song.folder),
            !reads.isUnread(SongLyrics.url(in: song.folder))
        else { return }
        isLookingUpLyrics = true
        defer { isLookingUpLyrics = false }
        do {
            // Imported meanwhile: those stand.
            if let found = try await LyricsLookup.practiceKit.lyrics(for: asked), lyrics == nil {
                keep(found)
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
                keep(found)
            } else {
                lyricsProblem = "LRCLIB has no lyrics for “\(asked.title)” by \(asked.artist)."
            }
        } catch LyricsLookup.Failure.busy {
            lyricsProblem = "LRCLIB is busy. Try again in a minute."
        } catch {
            lyricsProblem = "LRCLIB couldn't be reached. Check the internet connection."
        }
    }

    /// The song as LRCLIB is asked for it; nil when its file names no
    /// artist, which LRCLIB needs.
    private var lookupSong: LyricsLookup.Song? {
        song.info.artist.map { artist in
            LyricsLookup.Song(
                title: song.info.title ?? song.name, artist: artist, album: song.info.album,
                duration: durationSeconds > 0 ? durationSeconds : nil)
        }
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
    /// Under UI test, answers with the test's lyrics and never goes online.
    static var practiceKit: LyricsLookup {
        if let canned = ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_LYRICS"] {
            return LyricsLookup(userAgent: "PracticeKit UI test") { request in
                let body = try JSONSerialization.data(withJSONObject: ["syncedLyrics": canned])
                let response = HTTPURLResponse(
                    url: request.url ?? URL(filePath: "/"), statusCode: 200, httpVersion: nil,
                    headerFields: nil)
                return (body, response ?? URLResponse())
            }
        }
        return LyricsLookup(userAgent: userAgent)
    }

    /// How PracticeKit names itself to the services it asks: its name,
    /// version and home page, nothing about the person.
    static var userAgent: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
        return
            "PracticeKit/\(version as? String ?? "0") (https://github.com/jacob-delgado/practicekit)"
    }
}
