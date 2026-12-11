import Library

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

/// What an export of one song or many will make, counted before it
/// begins, to say how many files and where they go.
public struct ExportPlan: Equatable, Sendable {
    /// The songs exported: the one chosen, or every song that can play.
    public enum Songs: Equatable, Sendable {
        case chosen(Song)
        case every([Song])

        /// Each song exported.
        public var all: [Song] {
            switch self {
            case .chosen(let song): [song]
            case .every(let songs): songs
            }
        }
    }

    /// The songs exported.
    public let songs: Songs
    /// The files it will make.
    public private(set) var filesToMake = 0
    /// The files already made, which it keeps.
    public private(set) var filesKept = 0
    /// The songs whose files couldn't be read to count them: their tuning
    /// or their mixes folder. Their export says what to do.
    public private(set) var songsUncounted = 0

    init(songs: Songs) {
        self.songs = songs
    }

    /// Counts a song that will make `toMake` files and keep `kept`.
    mutating func add(toMake: Int, kept: Int) {
        filesToMake += toMake
        filesKept += kept
    }

    /// Notes a song whose files couldn't be read to count them.
    mutating func addUncounted() {
        songsUncounted += 1
    }

    /// What it will make and where, in plain words: "Makes 12 files of
    /// Harbor Road: practice mixes…".
    public var sentence: String {
        let songCount = songs.all.count
        guard songCount > 0 else {
            return "There are no songs to export yet. Import a song first."
        }
        let what: String
        let place: String
        switch songs {
        case .chosen(let song):
            what = song.name
            place = "They go in “mixes” in the song's folder in your library."
        case .every:
            what = songCount == 1 ? "your song" : "your \(songCount) songs"
            place = "Each song's go in “mixes” in its folder in your library."
        }
        var sentences: [String] = []
        if filesToMake > 0 {
            sentences.append(
                "Makes \(Self.files(filesToMake)) of \(what): practice mixes, each leaving out "
                    + "or turning down some instruments.")
            if filesKept > 0 { sentences.append("Keeps the \(filesKept) already made.") }
            sentences.append(place)
        } else if filesKept > 0 {
            sentences.append(
                "Every mix of \(what) is already made. To make them again, turn on “Make mixes "
                    + "again that already exist”.")
        }
        if songsUncounted > 0 {
            let songsFiles = songsUncounted == 1 ? "1 song's" : "\(songsUncounted) songs'"
            let their = songsUncounted == 1 ? "its" : "their"
            sentences.append(
                "\(songsFiles) files couldn't be read, so \(their) mixes aren't counted.")
        }
        return sentences.joined(separator: " ")
    }

    private static func files(_ count: Int) -> String {
        "\(count) \(count == 1 ? "file" : "files")"
    }
}
