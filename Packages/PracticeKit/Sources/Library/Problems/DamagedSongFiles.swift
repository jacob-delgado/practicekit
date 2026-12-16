import Foundation

/// A song's own files found damaged and set aside, said song by song: what
/// each song lost and what to do about it, the names the damaged files were
/// kept under left to the help.
struct DamagedSongFiles {
    /// A file set aside: what it held ("Harbor Road's sections"), its new
    /// name, and the folder it was kept in, when known, to show in Finder.
    struct File {
        let what: String
        let name: String
        let folder: URL?
        /// Whose it was (their takes), said to them alone; nil for the
        /// song's or the library's own, said to whoever practices.
        var owner: UUID?

        var url: URL? { folder?.appending(path: name) }

        func isHeard(by practicing: UUID?) -> Bool { owner.map { $0 == practicing } ?? true }
    }

    /// One song's files: its name, when what they held names it, and what
    /// each held ("sections") and was kept as.
    private struct SongsFiles {
        let song: String?
        var parts: [String]
        var keptAs: [String]
    }

    private(set) var files: [File] = []

    /// Notes `file`, set aside.
    mutating func add(_ file: File) {
        files.append(file)
    }

    /// The files said to the person `practicing`, nil for nobody: the
    /// song's and the library's own, and their own.
    func heard(by practicing: UUID?) -> DamagedSongFiles {
        var heard = self
        heard.files.removeAll { !$0.isHeard(by: practicing) }
        return heard
    }

    /// Forgets the files said to the person `practicing`, leaving the rest
    /// for whoever they're for.
    mutating func forget(heardBy practicing: UUID?) {
        files.removeAll { $0.isHeard(by: practicing) }
    }

    /// Forgets the person `id`'s files: they're gone.
    mutating func forget(ownedBy id: UUID) {
        files.removeAll { $0.owner == id }
    }

    /// Where the files were kept, to show in Finder.
    var urls: [URL] { files.compactMap(\.url) }

    /// A sentence for each song, in the order its files were found:
    /// "Couldn't read Harbor Road's sections and chords, so they start
    /// empty. Mark them again in the song." Nil with none.
    var sentence: String? {
        files.isEmpty ? nil : bySong.map(Self.sentence).joined(separator: " ")
    }

    /// The names each song's files were kept as: "Harbor Road's damaged
    /// files are kept as sections.damaged.json and chords.damaged.json."
    var help: String? {
        files.isEmpty ? nil : bySong.map(Self.help).joined(separator: " ")
    }

    /// The files, a song's together, in the order each song's first was
    /// found. A file whose `what` names no song stands alone.
    private var bySong: [SongsFiles] {
        var songs: [SongsFiles] = []
        for file in files {
            let named = Self.songAndPart(of: file.what)
            if let named, let index = songs.firstIndex(where: { $0.song == named.song }) {
                songs[index].parts.append(named.part)
                songs[index].keptAs.append(file.name)
            } else {
                songs.append(
                    SongsFiles(
                        song: named?.song, parts: [named?.part ?? file.what],
                        keptAs: [file.name]))
            }
        }
        return songs
    }

    /// `what` as its song and part, "Harbor Road" and "sections", when it
    /// names them so ("Harbor Road's sections"), as the app names a song's
    /// files. A part never holds "'s ", so the last one ends the song's
    /// name, which may.
    private static func songAndPart(of what: String) -> (song: String, part: String)? {
        guard let possessive = what.range(of: "'s ", options: .backwards) else { return nil }
        return (String(what[..<possessive.lowerBound]), String(what[possessive.upperBound...]))
    }

    /// The library's record of the people who were removed, whose takes
    /// are deleted wherever found: no song's, and one record. Its name
    /// holds no "'s ", which would make it a song's.
    static let peopleRemoved = "the record of the people who were removed"

    /// The parts a song's file holds that are one thing, not many.
    private static let singular: Set<String> = ["key name", "tab", "tuning"]

    /// What the person does in the song to have each part back; none for
    /// parts they can't make again (takes) or the app finds itself.
    private static let remedy: [String: String] = [
        "sections": "Mark", "chords": "Mark", "lyrics": "Add", "tab": "Add", "key name": "Set",
        "tuning": "Set", "mix, speed and key setting": "Set", "settings": "Set",
    ]

    private static func sentence(_ songsFiles: SongsFiles) -> String {
        // Nobody knows the record is there, so what begun anew costs is said:
        // "before", as one found in a removal goes on with the one removed.
        if songsFiles.song == nil, Set(songsFiles.parts) == [peopleRemoved] {
            return "Couldn't read PracticeKit's record of the people removed before, so any of "
                + "their takes still in your songs won't be deleted."
        }
        let parts = LibraryProblems.Problem.listed(songsFiles.parts)
        let isOne = songsFiles.parts.count == 1 && singular.contains(songsFiles.parts[0])
        let what = songsFiles.song.map { "\($0)'s \(parts)" } ?? parts
        let said = "Couldn't read \(what), so \(isOne ? "it starts" : "they start") empty."
        let remedies = Set(songsFiles.parts.map { remedy[$0] })
        guard remedies.count == 1, let only = remedies.first, let verb = only else { return said }
        return said + " \(verb) \(isOne ? "it" : "them") again in the song."
    }

    private static func help(_ songsFiles: SongsFiles) -> String {
        let names = songsFiles.keptAs.formatted(.list(type: .and))
        let files = songsFiles.keptAs.count == 1 ? "file is" : "files are"
        let whose = songsFiles.song.map { "\($0)'s damaged" } ?? "The damaged"
        let help = "\(whose) \(files) kept as \(names)."
        return help.prefix(1).uppercased() + help.dropFirst()
    }
}
