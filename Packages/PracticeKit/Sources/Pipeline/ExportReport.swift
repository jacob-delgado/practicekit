/// What an export of one song or many came to: the files made, the songs
/// that couldn't be exported, and whether the person stopped it. One song's
/// failure doesn't stop the rest.
public struct ExportReport: Equatable, Sendable {
    /// The files made so far.
    public private(set) var filesMade = 0
    /// A sentence for each song that couldn't be exported, saying what to do.
    public private(set) var problems: [String] = []
    /// Whether the person stopped it before it reached the last song.
    public private(set) var wasStopped = false

    /// An export with nothing made yet.
    public init() {}

    /// Counts the files one song's export made.
    public mutating func add(filesMade count: Int) {
        filesMade += count
    }

    /// Notes a song that couldn't be exported, in a sentence saying what to
    /// do about it.
    public mutating func add(problem sentence: String) {
        problems.append(sentence)
    }

    /// Notes that the person stopped it.
    public mutating func stop() {
        wasStopped = true
    }

    /// What it came to, in a sentence: "Made 12 files.", "Every mix was
    /// already there.", or that it was stopped.
    public var summary: String {
        let files = "\(filesMade) \(filesMade == 1 ? "file" : "files")"
        if wasStopped {
            return filesMade == 0
                ? "Stopped before any files were made." : "Stopped after making \(files)."
        }
        if filesMade > 0 { return "Made \(files)." }
        return problems.isEmpty ? "Every mix was already there." : "No files were made."
    }
}
