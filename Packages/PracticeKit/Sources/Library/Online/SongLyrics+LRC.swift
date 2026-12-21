import Foundation
import PracticeVocabulary

/// Lyrics as LRC, the format an .lrc file and LRCLIB give them in, which
/// other players read too.
extension SongLyrics {
    /// The latest time a line may have: a day. Anything later, or not a
    /// number at all, comes from a broken or hostile file and is dropped.
    static let longest = 86_400.0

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
            self.init(lines: Self.trimmed(plain))
        } else {
            // Stable, so lines sharing a time keep the file's order.
            self.init(lines: Self.inOrder(timed, offset: offset))
        }
    }

    /// `timed` in the order sung, each moved sooner by `offset` seconds,
    /// never before the song starts nor past ``longest``.
    private static func inOrder(_ timed: [Line], offset: Double) -> [Line] {
        timed.enumerated()
            .sorted { ($0.element.time ?? 0, $0.offset) < ($1.element.time ?? 0, $1.offset) }
            .map {
                Line(
                    time: min(max(($0.element.time ?? 0) - offset, 0), longest),
                    text: $0.element.text)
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
