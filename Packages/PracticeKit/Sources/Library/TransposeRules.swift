import Audio
import Foundation

/// Per-song transposition from a `transpose.txt` file:
///
/// ```text
/// # semitones | part of the file name (case-insensitive)
/// +1 | Warning          song tuned a half step down; play in standard tuning
/// -2 | Good Riddance    song uses capo 2; play the shapes without one
/// ```
public struct TransposeRules: Sendable {
    private struct Rule: Sendable {
        let semitones: Semitones
        let needle: String
    }

    private let rules: [Rule]

    /// One message per line that could not be read, naming its line number.
    public let problems: [String]

    /// Rules parsed from a file's text.
    public init(parsing text: String) {
        var rules: [Rule] = []
        var problems: [String] = []
        for (index, rawLine) in text.split(separator: "\n", omittingEmptySubsequences: false)
            .enumerated()
        {
            let line = rawLine.prefix { $0 != "#" }.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            if let rule = Self.rule(from: line) {
                rules.append(rule)
            } else {
                problems.append("line \(index + 1): expected \"+1 | song name\", got \"\(line)\"")
            }
        }
        self.rules = rules
        self.problems = problems
    }

    /// Rules from a file; a file that does not exist means no rules.
    public static func load(from url: URL) throws -> TransposeRules {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
            return TransposeRules(parsing: "")
        }
        return TransposeRules(parsing: try String(contentsOf: url, encoding: .utf8))
    }

    /// The shift for a song: the first rule whose name appears in its path,
    /// ignoring case, or `fallback` when none does.
    public func semitones(for path: String, default fallback: Semitones) -> Semitones {
        let haystack = path.lowercased()
        return rules.first { haystack.contains($0.needle) }?.semitones ?? fallback
    }

    private static func rule(from line: String) -> Rule? {
        let parts = line.split(separator: "|", maxSplits: 1)
        guard parts.count == 2,
            let value = Double(parts[0].trimmingCharacters(in: .whitespaces))
        else { return nil }
        let needle = parts[1].trimmingCharacters(in: .whitespaces).lowercased()
        return needle.isEmpty ? nil : Rule(semitones: Semitones(value), needle: needle)
    }
}
