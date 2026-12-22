import Foundation

/// Each journal version: its layout's fingerprint and its stored enums'
/// raw values, one entry a version, oldest first. `just journal-shape`
/// appends a raised version's entry and rewrites the newest, which on a
/// branch follows the code: a version lands when it reaches main. There
/// scripts/check-journal-versions.sh keeps each entry as it landed, but
/// for raw values added, so a change of shape the version didn't follow
/// is found: a store keeps the layout of its version, and its rows the
/// raw values they were written with.
public struct JournalVersions: Equatable, Sendable {
    /// One version.
    public struct Entry: Equatable, Sendable {
        /// The version.
        public let version: Int
        /// Its layout's fingerprint.
        public let fingerprint: String
        /// Each stored enum's raw values, by column ("Goal.kindValue").
        public let rawValues: [String: [String]]

        /// `shape`'s version, fingerprint and raw values.
        public init(_ shape: JournalShape) {
            version = shape.version
            fingerprint = shape.fingerprint
            rawValues = shape.rawValues
        }

        /// The entry `lines` write: its version, its fingerprint, then a
        /// line for each stored enum.
        fileprivate init(reading lines: [Line]) throws(Unreadable) {
            guard let first = lines.first else { throw Unreadable(line: 0) }
            guard let version = first.text.wholeMatch(of: /version (\d+)/).flatMap({ Int($0.1) })
            else { throw Unreadable(line: first.number) }
            let second = lines.dropFirst().first
            guard let fingerprint = second?.text.wholeMatch(of: /fingerprint ([0-9a-f]{64})/)?.1
            else { throw Unreadable(line: second?.number ?? first.number + 1) }
            var rawValues: [String: [String]] = [:]
            for line in lines.dropFirst(2) {
                guard let stored = line.text.wholeMatch(of: /enum (\S+): (.+)/) else {
                    throw Unreadable(line: line.number)
                }
                rawValues[String(stored.1)] = stored.2.split(separator: ", ").map(String.init)
            }
            self.version = version
            self.fingerprint = String(fingerprint)
            self.rawValues = rawValues
        }
    }

    /// A line of a record, and where it is.
    fileprivate struct Line {
        let number: Int
        let text: Substring
    }

    /// What a record and a shape disagree on, each said with what to do.
    public enum Problem: Equatable, Sendable, CustomStringConvertible {
        /// The shape's version is the next, and has no entry yet.
        case notRecorded(version: Int)
        /// A version is not above the one before it.
        case wentDown(to: Int, after: Int)
        /// A version is more than one above the one before it.
        case skipped(to: Int, after: Int)
        /// The newest entry isn't the shape at its version: its layout
        /// or its raw values changed.
        case outOfDate(version: Int)

        /// The problem, and how to put it right.
        public var description: String {
            switch self {
            case .notRecorded(let version):
                "Journal version \(version) isn't recorded: run just journal-shape."
            case .wentDown(let version, let before):
                "Journal version \(version) comes after \(before), but a version only goes up."
            case .skipped(let version, let before):
                "Journal version \(version) comes after \(before), but a version goes up by one: "
                    + "set Journal.schemaVersion to \(before + 1), then run just journal-shape."
            case .outOfDate(let version):
                "The record's entry for journal version \(version) isn't the journal's shape: "
                    + "run just journal-shape."
            }
        }
    }

    /// A line of a record that isn't one.
    public struct Unreadable: Error, Equatable, CustomStringConvertible {
        /// The line, counted from 1.
        public let line: Int

        /// What couldn't be read.
        public var description: String { "Line \(line) of the journal's versions can't be read." }
    }

    /// The entries, oldest first.
    public let entries: [Entry]

    /// A record of `entries`, oldest first.
    public init(_ entries: [Entry] = []) {
        self.entries = entries
    }

    /// The record `text` holds, as ``text`` writes it: entries apart,
    /// each its version's line, its fingerprint's, then its enums'; a
    /// line that begins with `#` is a note.
    public init(parsing text: String) throws(Unreadable) {
        var blocks: [[Line]] = [[]]
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        for (index, line) in lines.enumerated() where !line.hasPrefix("#") {
            if line.isEmpty {
                blocks.append([])
            } else {
                blocks[blocks.count - 1].append(Line(number: index + 1, text: line))
            }
        }
        var entries: [Entry] = []
        for block in blocks where !block.isEmpty {
            entries.append(try Entry(reading: block))
        }
        self.entries = entries
    }

    /// The record as committed: each entry's version, fingerprint and raw
    /// values, a line each, the entries apart.
    public var text: String {
        let header = [
            "# Each journal version, written by `just journal-shape`: an entry appended when",
            "# Journal.schemaVersion is raised, and the newest rewritten until it reaches",
            "# main. An entry on main stays as it landed, but for raw values added",
            "# (scripts/check-journal-versions.sh).",
        ]
        let entries = entries.map { entry in
            ["", "version \(entry.version)", "fingerprint \(entry.fingerprint)"]
                + entry.rawValues.keys.sorted().map {
                    "enum \($0): \((entry.rawValues[$0] ?? []).joined(separator: ", "))"
                }
        }
        return (header + entries.flatMap { $0 }).joined(separator: "\n") + "\n"
    }

    /// The record with `shape`'s entry: after its newest when `shape`'s
    /// version is the next, or it has none; in place of its newest at the
    /// newest's version, the entries before as they were; as it is
    /// otherwise, for ``problems(with:)`` to say what's wrong.
    public func recording(_ shape: JournalShape) -> JournalVersions {
        guard let newest = entries.last else { return JournalVersions([Entry(shape)]) }
        switch shape.version {
        case newest.version: return JournalVersions(entries.dropLast() + [Entry(shape)])
        case newest.version + 1: return JournalVersions(entries + [Entry(shape)])
        default: return self
        }
    }

    /// What's wrong with this record as the record of `shape`: none when
    /// each version follows the one before by one and the newest is
    /// `shape`'s entry, its version, fingerprint and raw values.
    public func problems(with shape: JournalShape) -> [Problem] {
        let order = zip(entries, entries.dropFirst()).compactMap {
            Self.problem(going: $1.version, after: $0.version)
        }
        guard let newest = entries.last else { return [.notRecorded(version: shape.version)] }
        if shape.version != newest.version {
            return order
                + [
                    Self.problem(going: shape.version, after: newest.version)
                        ?? .notRecorded(version: shape.version)
                ]
        }
        return newest == Entry(shape) ? order : order + [.outOfDate(version: shape.version)]
    }

    /// What's wrong with `version` coming after `before`: nil when it's
    /// one above.
    private static func problem(going version: Int, after before: Int) -> Problem? {
        if version <= before { return .wentDown(to: version, after: before) }
        if version > before + 1 { return .skipped(to: version, after: before) }
        return nil
    }
}
