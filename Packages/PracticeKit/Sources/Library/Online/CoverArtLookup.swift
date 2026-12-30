import Foundation

/// Finds a song's cover art in Apple's iTunes Search API, which needs no
/// key. Sends only the song's artist and title and names the app in the
/// User-Agent; downloads artwork only from Apple's image servers.
public struct CoverArtLookup: Sendable {
    /// What is asked about a song.
    public struct Song: Equatable, Sendable {
        /// The title tag, or the folder's name.
        public var title: String
        /// The artist tag.
        public var artist: String
        /// The album tag, when known; it settles a tie.
        public var album: String?
        /// The length in seconds, when known; it settles a tie.
        public var duration: Double?

        /// A song to look up.
        public init(title: String, artist: String, album: String? = nil, duration: Double? = nil) {
            self.title = title
            self.artist = artist
            self.album = album
            self.duration = duration
        }
    }

    /// Why a lookup gave nothing.
    public enum Failure: Error, Equatable {
        /// Apple asked to slow down, or is busy.
        case busy
        /// An answer the lookup couldn't read.
        case unreadable(status: Int)
    }

    /// Fetches a request; URLSession's by default, a stand-in in tests.
    public typealias Fetch = LyricsLookup.Fetch

    private let userAgent: String
    private let fetch: Fetch

    /// A lookup naming the app as `userAgent`.
    public init(
        userAgent: String,
        fetch: @escaping Fetch = { try await URLSession.shared.data(for: $0) }
    ) {
        self.userAgent = userAgent
        self.fetch = fetch
    }

    /// The search for `song`: its artist and title, songs only.
    public func request(for song: Song) -> URLRequest {
        var parts = URLComponents(string: "https://itunes.apple.com/search") ?? URLComponents()
        parts.queryItems = [
            URLQueryItem(name: "term", value: "\(song.artist) \(song.title)"),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "10"),
        ]
        return get(parts.url ?? URL(filePath: "/"))
    }

    /// The artwork for `song`, as JPEG or PNG data; nil when Apple has no
    /// track that matches it.
    public func artwork(for song: Song) async throws -> Data? {
        let results = try await search(song)
        guard let match = Self.best(results, for: song),
            let url = Self.large(match.artworkUrl100)
        else { return nil }
        let (data, response) = try await fetch(get(url))
        try Self.check(response)
        guard Self.isImage(data) else { throw Failure.unreadable(status: 200) }
        return data
    }

    private func search(_ song: Song) async throws -> [Track] {
        let (data, response) = try await fetch(request(for: song))
        try Self.check(response)
        do {
            return try JSONDecoder().decode(Answer.self, from: data).results
        } catch {
            throw Failure.unreadable(status: 200)
        }
    }

    private func get(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15
        return request
    }

    private static func check(_ response: URLResponse) throws {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200: return
        case 403, 429, 503: throw Failure.busy
        default: throw Failure.unreadable(status: status)
        }
    }
}

// MARK: - Choosing the track

extension CoverArtLookup {
    /// One track in Apple's answer.
    private struct Track: Decodable {
        let trackName: String?
        let artistName: String?
        let collectionName: String?
        let trackTimeMillis: Double?
        let artworkUrl100: String?
    }

    private struct Answer: Decodable {
        let results: [Track]
    }

    /// The track that is `song`: the same artist and title (a demo or live
    /// take, with words added in brackets, only when nothing closer
    /// matches), the album and length settling a tie.
    private static func best(_ tracks: [Track], for song: Song) -> Track? {
        let artist = normalized(song.artist)
        let title = normalized(song.title)
        let bare = normalized(withoutAdditions(song.title))
        var best: (track: Track, score: Int)?
        for track in tracks {
            guard let name = track.trackName, let by = track.artistName,
                normalized(by) == artist, track.artworkUrl100 != nil
            else { continue }
            var score: Int
            if normalized(name) == title {
                score = 4
            } else if normalized(withoutAdditions(name)) == bare {
                score = 2
            } else {
                continue
            }
            if let album = song.album, normalized(track.collectionName ?? "") == normalized(album) {
                score += 1
            }
            if let duration = song.duration, let millis = track.trackTimeMillis,
                abs(millis / 1000 - duration) <= 5
            {
                score += 1
            }
            if score > (best?.score ?? 0) { best = (track, score) }
        }
        return best?.track
    }

    /// Lower case, without accents, "the", punctuation or extra spaces.
    private static func normalized(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let words = folded.components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        return (words.first == "the" ? Array(words.dropFirst()) : words).joined(separator: " ")
    }

    /// A title without what's added after it: "(Remastered 2009)",
    /// "[Live]", " - Single Version".
    private static func withoutAdditions(_ title: String) -> String {
        var cut = title
        for mark in [" (", " [", " - "] {
            if let range = cut.range(of: mark) { cut = String(cut[..<range.lowerBound]) }
        }
        return cut
    }

    /// The 600-pixel artwork for a 100-pixel artwork address, only from
    /// Apple's image servers over HTTPS.
    private static func large(_ small: String?) -> URL? {
        guard let small, let url = URL(string: small), url.scheme == "https",
            let host = url.host(), host == "mzstatic.com" || host.hasSuffix(".mzstatic.com"),
            url.lastPathComponent.hasPrefix("100x100")
        else { return nil }
        let name = url.lastPathComponent.replacingOccurrences(of: "100x100", with: "600x600")
        return url.deletingLastPathComponent().appending(path: name)
    }

    /// Whether `data` starts as a JPEG or PNG does.
    private static func isImage(_ data: Data) -> Bool {
        data.starts(with: [0xFF, 0xD8, 0xFF]) || data.starts(with: [0x89, 0x50, 0x4E, 0x47])
    }
}

// MARK: - Kept beside the song

extension CoverArt {
    /// How long a song with no artwork found waits before it is asked again.
    public static let retryAfter: TimeInterval = 30 * 24 * 60 * 60

    /// Saves artwork `data` as the song's cover, cover.jpg or cover.png
    /// by its format, then removes a cover under the other name: the
    /// library lists cover.jpg first, so one left there would hide the
    /// new cover.
    public static func save(_ data: Data, in songFolder: URL) throws {
        let name = fileName(for: data)
        try data.write(to: songFolder.appending(path: name), options: .atomic)
        for other in names where other != name {
            do {
                try FileManager.default.removeItem(at: songFolder.appending(path: other))
            } catch CocoaError.fileNoSuchFile {
                // None there, which is most songs.
            }
        }
    }

    /// Saves artwork `data` as the cover of the song in `songFolder`
    /// (``save(_:in:)``) unless it has one now: one chosen since it had
    /// none is never replaced. Returns whether it saved it.
    public static func saveUnlessOne(_ data: Data, in songFolder: URL) throws -> Bool {
        let hasOne = names.contains {
            FileManager.default.fileExists(
                atPath: songFolder.appending(path: $0).path(percentEncoded: false))
        }
        guard !hasOne else { return false }
        try save(data, in: songFolder)
        return true
    }

    /// Whether a song should be looked up at `date`, its last lookup that
    /// found no artwork at `notFoundAt`: one more than ``retryAfter`` ago,
    /// or none (nil).
    public static func shouldLookUp(notFoundAt: Date?, at date: Date) -> Bool {
        guard let notFoundAt else { return true }
        return date.timeIntervalSince(notFoundAt) >= retryAfter
    }
}
