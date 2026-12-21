import Foundation
import PracticeVocabulary

/// Looks up a song's lyrics in LRCLIB, a free, open lyrics database that
/// needs no key. Sends only the song's title, artist, album and length, and
/// names the app in the User-Agent; nothing about the person.
public struct LyricsLookup: Sendable {
    /// What is asked about a song.
    public struct Song: Equatable, Sendable {
        /// The title tag.
        public var title: String
        /// The artist tag.
        public var artist: String
        /// The album tag, when known; it helps the match.
        public var album: String?
        /// The length in seconds; LRCLIB matches within two seconds.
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
        /// LRCLIB is busy; try again after this many seconds.
        case busy(retryAfter: Double?)
        /// An answer the lookup couldn't read.
        case unreadable(status: Int)
    }

    /// Fetches a request; URLSession's by default, a stand-in in tests.
    public typealias Fetch = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private let userAgent: String
    private let fetch: Fetch

    /// A lookup naming the app as `userAgent`, for example
    /// "PracticeKit/0.1.3 (https://github.com/jacob-delgado/practicekit)".
    public init(
        userAgent: String,
        fetch: @escaping Fetch = { try await URLSession.shared.data(for: $0) }
    ) {
        self.userAgent = userAgent
        self.fetch = fetch
    }

    /// The request for `song`.
    public func request(for song: Song) -> URLRequest {
        var parts = URLComponents(string: "https://lrclib.net/api/get") ?? URLComponents()
        var items = [
            URLQueryItem(name: "track_name", value: song.title),
            URLQueryItem(name: "artist_name", value: song.artist),
        ]
        if let album = song.album, !album.isEmpty {
            items.append(URLQueryItem(name: "album_name", value: album))
        }
        if let duration = song.duration, (1...3600).contains(duration) {
            items.append(URLQueryItem(name: "duration", value: "\(Int(duration.rounded()))"))
        }
        parts.queryItems = items
        var request = URLRequest(url: parts.url ?? URL(filePath: "/"))
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15
        return request
    }

    /// The lyrics LRCLIB has for `song`, timed when it has them timed; nil
    /// when it has none, or the song is instrumental.
    public func lyrics(for song: Song) async throws -> SongLyrics? {
        let (data, response) = try await fetch(request(for: song))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200: break
        case 404: return nil
        case 429, 503:
            let wait = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Retry-After")
            throw Failure.busy(retryAfter: wait.flatMap(Double.init))
        default: throw Failure.unreadable(status: status)
        }
        let record: Record
        do {
            record = try JSONDecoder().decode(Record.self, from: data)
        } catch {
            throw Failure.unreadable(status: status)
        }
        if record.instrumental { return nil }
        for text in [record.syncedLyrics, record.plainLyrics] {
            guard let text, !text.isEmpty else { continue }
            let lyrics = SongLyrics(lrc: text)
            if !lyrics.lines.isEmpty { return lyrics }
        }
        return nil
    }

    /// The fields of an LRCLIB record the lookup reads.
    private struct Record: Decodable {
        let instrumental: Bool
        let plainLyrics: String?
        let syncedLyrics: String?

        init(from decoder: any Decoder) throws {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            instrumental = try fields.decodeIfPresent(Bool.self, forKey: .instrumental) ?? false
            plainLyrics = try fields.decodeIfPresent(String.self, forKey: .plainLyrics)
            syncedLyrics = try fields.decodeIfPresent(String.self, forKey: .syncedLyrics)
        }

        private enum CodingKeys: String, CodingKey {
            case instrumental, plainLyrics, syncedLyrics
        }
    }
}
