import Foundation

/// What an export of one song or many came to: the mixes made, the songs
/// that couldn't be exported, and whether the person stopped it. One song's
/// failure doesn't stop the rest.
public struct ExportReport: Equatable, Sendable {
    /// The files made so far.
    public private(set) var filesMade = 0
    /// The mixes renamed and retagged for their song's tempo now.
    public private(set) var filesRenamed = 0
    /// The songs whose mixes were renamed for their tempo now.
    private var songsRenamed = 0
    /// The mixes made before their song's artwork changed, given it.
    public private(set) var filesGivenArtwork = 0
    /// The mixes made before their song's artwork changed that couldn't
    /// be given it.
    public private(set) var filesNotGivenArtwork = 0
    /// A sentence for each song that couldn't be exported, saying what to do.
    public private(set) var problems: [String] = []
    /// A sentence for each song whose mixes were made without something it
    /// has, saying what to do about it: something to know, as its mixes
    /// are made.
    public private(set) var notes: [String] = []
    /// Whether the person stopped it before it reached the last song.
    public private(set) var wasStopped = false

    /// How many songs the export was of: "their song's tempo" for
    /// several, as the sheet says it.
    private let songsExported: Int

    /// An export of `songsExported` songs with nothing made yet.
    public init(songsExported: Int = 1) {
        self.songsExported = songsExported
    }

    /// Counts the files one song's export made.
    public mutating func add(filesMade count: Int) {
        filesMade += count
    }

    /// Counts the mixes one song's export renamed for its tempo now.
    public mutating func add(filesRenamed count: Int) {
        guard count > 0 else { return }
        filesRenamed += count
        songsRenamed += 1
    }

    /// Notes a song that couldn't be exported, in a sentence saying what to
    /// do about it.
    public mutating func add(problem sentence: String) {
        problems.append(sentence)
    }

    /// Why a song's mixes were made without its cover.
    public enum CoverLeftOut: Equatable, Sendable {
        /// The cover isn't a picture PracticeKit can read.
        case notAPicture
        /// Its file couldn't be read from the disk.
        case fileUnreadable
    }

    /// Notes that `song`'s mixes were made without its artwork, or kept
    /// without it, made before it, and
    /// `why`: for artwork that isn't a picture, how to choose some, from
    /// the song chosen in the sidebar, as the sheet's own song may not be
    /// the window's once it closes, which the next export puts on these
    /// mixes;
    /// for artwork its disk wouldn't give, only that, as it may be a
    /// picture choosing again wouldn't change.
    public mutating func add(coverLeftOutOf song: String, because why: CoverLeftOut) {
        switch why {
        case .notAPicture:
            notes.append(
                "\(song)'s mixes don't have its artwork, as its saved artwork isn't a picture "
                    + "PracticeKit can read. To add one, choose \(song) in the sidebar, then "
                    + "Song › Choose Artwork…; the next export puts it on these mixes.")
        case .fileUnreadable:
            notes.append(
                "\(song)'s mixes don't have its artwork, as its artwork couldn't be read from "
                    + "your library's disk. Check that the disk is connected, then export again.")
        }
    }

    /// Counts the mixes one song's export gave its artwork, changed
    /// since they were made.
    public mutating func add(filesGivenArtwork count: Int) {
        filesGivenArtwork += count
    }

    /// Notes that `mixes` of `song`, each a file's name, couldn't be given
    /// its new artwork, naming up to three, and what to do: Export Again,
    /// which tries them again, as they are still older than it, and, for
    /// one it never can, what most likely stops it: Finder's Locked. A
    /// note, as the song's mixes are all there; one Export Again answers
    /// (``filesNotGivenArtwork``).
    public mutating func add(artworkNotPutOn mixes: [String], of song: String) {
        guard !mixes.isEmpty else { return }
        filesNotGivenArtwork += mixes.count
        let named = ExportPlan.named(mixes.map { "“\($0)”" })
        let one = mixes.count == 1
        let lacking =
            one
            ? "mix \(named) doesn't have the new artwork, as it couldn't be changed."
            : "mixes \(named) don't have the new artwork, as they couldn't be changed."
        let (they, are, them) = one ? ("it", "it", "it") : ("they", "they", "them")
        notes.append(
            "\(song)'s \(lacking) Click Export Again to try once more. If \(they) still can't "
                + "be, \(are) may be locked: select \(them) in Finder, choose File › Get Info, "
                + "and turn off Locked.")
    }

    /// Notes that the person stopped it.
    public mutating func stop() {
        wasStopped = true
    }

    /// What it came to, in a sentence: "Made 12 mixes.", "Every mix was
    /// already there.", or that it was stopped; and the mixes given their
    /// song's new artwork, if any, as done: "Gave 12 mixes the new
    /// artwork.", before a stop, which ends what was done. Each file is a
    /// mix, as the sheet and its progress count them.
    public var summary: String {
        guard filesGivenArtwork > 0 else { return made }
        let artwork = "Gave \(ExportPlan.mixes(filesGivenArtwork)) the new artwork."
        if wasStopped { return "\(artwork) \(made)" }
        guard filesMade > 0 || filesRenamed > 0 else { return artwork }
        return "\(made) \(artwork)"
    }

    /// What it made, or that it was stopped, in a sentence.
    private var made: String {
        let mixes = ExportPlan.mixes(filesMade)
        if wasStopped {
            return filesMade == 0
                ? "Stopped before any mixes were made." : "Stopped after making \(mixes)."
        }
        // Only their names and tags gave the old tempo: their sound is as
        // it was.
        let several = songsExported > 1 || songsRenamed > 1
        let renamed = "for \(several ? "their" : "the") song's tempo now"
        if filesMade > 0 {
            return filesRenamed > 0
                ? "Made \(mixes), and renamed \(filesRenamed) \(renamed)." : "Made \(mixes)."
        }
        if filesRenamed > 0 { return "Renamed \(ExportPlan.mixes(filesRenamed)) \(renamed)." }
        // Not where a song's mixes lack something it has, as a note says:
        // none was needed all the same, which a failure can't say.
        guard problems.isEmpty else { return "No mixes were made." }
        return notes.isEmpty ? "Every mix was already there." : "No new mixes were needed."
    }
}
