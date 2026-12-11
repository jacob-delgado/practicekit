import Foundation

/// A song's lyrics, each line with the time it is sung, or plain lines when
/// nothing gives their times. Kept as `lyrics.lrc` beside the song, in the
/// LRC format other players read too.
public struct SongLyrics: Equatable, Sendable {
    /// One line of the lyrics.
    public struct Line: Equatable, Sendable {
        /// Seconds into the song when it is sung; nil when not known.
        public var time: Double?
        /// The words; empty for a gap between verses.
        public var text: String

        /// A line sung at `time`.
        public init(time: Double?, text: String) {
            self.time = time
            self.text = text
        }
    }

    /// The lines, in the order they are sung.
    public var lines: [Line]

    /// Lyrics of `lines`.
    public init(lines: [Line]) {
        self.lines = lines
    }

    /// Whether every line has a time, so the lyrics can follow the song.
    public var isTimed: Bool {
        !lines.isEmpty && lines.allSatisfy { $0.time != nil }
    }

    /// The line being sung at `time`: the last one that has started. Nil
    /// before the first, or when the lyrics aren't timed.
    public func lineIndex(at time: Double) -> Int? {
        guard isTimed else { return nil }
        return lines.lastIndex { ($0.time ?? .infinity) <= time }
    }

    /// The file's name beside the song.
    static let fileName = "lyrics.lrc"

    /// The file the song's lyrics are kept in, beside the song in
    /// `songFolder`.
    public static func url(in songFolder: URL) -> URL {
        songFolder.appending(path: fileName)
    }

    /// The latest time a line may have: a day. Anything later, or not a
    /// number at all, comes from a broken or hostile file and is dropped.
    static let longest = 86_400.0

    /// The lyrics saved beside the song, or nil when none were.
    public static func load(from songFolder: URL) throws(SongFile.Failure) -> SongLyrics? {
        guard let text = try SongFile.readText(from: songFolder.appending(path: fileName)) else {
            return nil
        }
        let lyrics = SongLyrics(lrc: text)
        return lyrics.lines.isEmpty ? nil : lyrics
    }

    /// The mark left beside a song whose lyrics the person removed.
    static let removedMark = ".lyrics-removed"

    /// Saves the lyrics beside the song, replacing the file atomically.
    public func save(to songFolder: URL) throws {
        try Data(lrc.utf8).write(to: songFolder.appending(path: Self.fileName), options: .atomic)
        try Self.removeIfThere(songFolder.appending(path: Self.removedMark))
    }

    /// Removes the lyrics saved beside the song, if any, and marks them
    /// removed, so they aren't looked up again unasked.
    public static func remove(from songFolder: URL) throws {
        try removeIfThere(songFolder.appending(path: fileName))
        try Data().write(to: songFolder.appending(path: removedMark), options: .atomic)
    }

    /// Whether the person removed the song's lyrics since they were last
    /// saved.
    public static func wereRemoved(in songFolder: URL) -> Bool {
        FileManager.default.fileExists(atPath: songFolder.appending(path: removedMark).path)
    }

    private static func removeIfThere(_ url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }
}

// MARK: - LRC

extension SongLyrics {
    /// Reads LRC text: `[mm:ss.xx]words` lines, a line repeated under
    /// several stamps, an `[offset:±ms]` tag, and word stamps (`<mm:ss.xx>`),
    /// which are dropped. Text with no stamps at all is read as plain lines.
    public init(lrc text: String) {
        var timed: [Line] = []
        var plain: [Line] = []
        var offset = 0.0
        for raw in text.components(separatedBy: .newlines) {
            var rest = Substring(raw.trimmingCharacters(in: .whitespaces))
            var times: [Double] = []
            while rest.first == "[", let close = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<close]
                if let time = Self.seconds(tag) {
                    times.append(time)
                } else if let ms = Self.offset(tag) {
                    offset = ms / 1000
                }
                rest = rest[rest.index(after: close)...]
            }
            let words = Self.withoutWordStamps(rest).trimmingCharacters(in: .whitespaces)
            if times.isEmpty {
                // A tag line ([ar:], [ti:]) isn't a lyric.
                if !raw.hasPrefix("[") { plain.append(Line(time: nil, text: words)) }
            } else {
                timed += times.filter { $0 <= Self.longest }.map { Line(time: $0, text: words) }
            }
        }
        if timed.isEmpty {
            lines = Self.trimmed(plain)
        } else {
            // Stable, so lines sharing a time keep the file's order.
            lines = timed.enumerated()
                .sorted { ($0.element.time ?? 0, $0.offset) < ($1.element.time ?? 0, $1.offset) }
                .map {
                    Line(
                        time: min(max(($0.element.time ?? 0) - offset, 0), Self.longest),
                        text: $0.element.text)
                }
        }
    }

    /// The lyrics as LRC: stamped lines when timed, plain lines when not.
    public var lrc: String {
        lines.map { line in
            guard let time = line.time else { return line.text }
            return "[\(Self.stamp(time))]\(line.text)"
        }
        .joined(separator: "\n") + "\n"
    }

    /// `mm:ss.xx`, `mm:ss.xxx` or `mm:ss` as seconds; nil for anything else.
    static func seconds(_ tag: Substring) -> Double? {
        let parts = tag.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let minutes = Int(parts[0]), (0...1440).contains(minutes),
            let seconds = Double(parts[1].replacingOccurrences(of: ",", with: ".")),
            seconds >= 0, seconds < 60, parts[1].first?.isNumber == true
        else { return nil }
        return Double(minutes) * 60 + seconds
    }

    /// The milliseconds of an `offset:±n` tag; positive shows lines sooner.
    static func offset(_ tag: Substring) -> Double? {
        guard tag.lowercased().hasPrefix("offset:"),
            let ms = Double(tag.dropFirst("offset:".count).trimmingCharacters(in: .whitespaces)),
            ms.isFinite, abs(ms) <= longest * 1000
        else { return nil }
        return ms
    }

    /// `time` as `mm:ss.xx`.
    static func stamp(_ time: Double) -> String {
        let bounded = time.isFinite ? min(max(time, 0), longest) : 0
        let hundredths = Int((bounded * 100).rounded())
        let minutes = hundredths / 6000
        let seconds = Double(hundredths % 6000) / 100
        return String(format: "%02d:%05.2f", minutes, seconds)
    }

    private static func withoutWordStamps(_ text: Substring) -> String {
        text.replacingOccurrences(
            of: #"<\d+:\d+(?:[.,]\d+)?>"#, with: "", options: .regularExpression)
    }

    /// Without blank lines at the start and end.
    private static func trimmed(_ lines: [Line]) -> [Line] {
        guard let first = lines.firstIndex(where: { !$0.text.isEmpty }),
            let last = lines.lastIndex(where: { !$0.text.isEmpty })
        else { return [] }
        return Array(lines[first...last])
    }
}
