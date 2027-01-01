import Audio
import Foundation
import PracticeVocabulary

/// One file export makes for a song: a recipe at a speed and a
/// transposition, named by ``MixFileName``.
public struct ExportVariant: Equatable, Sendable {
    /// The mix.
    public let recipe: MixRecipe
    /// The playback speed; below 1 is slower.
    public let speed: Double
    /// The transposition the person asked for (tuning correction is added
    /// when rendering, not named).
    public let transpose: Semitones

    /// `guitar only [+1 semitone] @75%`.
    public var label: String {
        var label = recipe.name
        if transpose.value != 0 { label += " [\(transpose)]" }
        if speed != 1 { label += " @\(Int((speed * 100).rounded()))%" }
        return label
    }

    /// Every variant for a song transposed by `transpose`, with the slowed
    /// recipes also at each of `speeds`: the original key first, then the
    /// transposed one.
    public static func all(transpose: Semitones, speeds: [Double]) -> [ExportVariant] {
        let keys = transpose.value == 0 ? [Semitones(0)] : [Semitones(0), transpose]
        return keys.flatMap { key in
            MixRecipe.all.filter { key.value == 0 || $0.isTransposed }.flatMap { recipe in
                let extra = recipe.isSlowed ? speeds.filter { $0 != 1 } : []
                return ([1] + extra).map {
                    ExportVariant(recipe: recipe, speed: $0, transpose: key)
                }
            }
        }
    }

    /// `<title> - <label> - 120 BPM.m4a`, or without the tempo when unknown
    /// (``MixFileName``): the song's `tempo` at this speed, as the app
    /// says it (``SongTempo/bpm(atSpeed:)``).
    public func fileName(title: String, tempo: SongTempo, fileExtension: String) -> String {
        MixFileName.name(
            title: title, label: label, bpm: tempo.bpm(atSpeed: speed),
            fileExtension: fileExtension)
    }

    /// `<title> [<label>] (120 BPM)`, the title tag, with the song's
    /// `tempo` at this speed as the file's name gives it.
    public func title(song title: String, tempo: SongTempo) -> String {
        let bpm = tempo.bpm(atSpeed: speed).map { " (\($0) BPM)" } ?? ""
        return "\(title) [\(label)]\(bpm)"
    }

    /// The title of the song a mix's title `tag` was made for, less what
    /// ``title(song:tempo:)`` added; nil for a tag no mix has.
    public static func songTitle(ofTitleTag tag: String) -> String? {
        var tagged = tag[...]
        if let tempo = tagged.wholeMatch(of: /(.*) \([0-9]+ BPM\)/) { tagged = tempo.1 }
        return title(in: tagged, beforeLabelOpenedBy: " [", closedBy: "]")
    }

    /// A mix's album tag: its song's album, or "Practice" for a song with
    /// none, marked as practice tracks.
    public static func albumTag(of album: String?) -> String {
        "\(album ?? noAlbum)\(practiceTracks)"
    }

    /// The album of the song a mix's album `tag` was made for: none for
    /// one tagged as a song with none (``albumTag(of:)``), though a song
    /// whose album was "Practice" can't be told from it.
    public static func album(ofTag tag: String) -> String? {
        guard tag.hasSuffix(practiceTracks) else { return tag }
        let album = String(tag.dropLast(practiceTracks.count))
        return album == noAlbum ? nil : album
    }

    /// What a mix's album tag names for a song with no album.
    private static let noAlbum = "Practice"
    /// What a mix's album tag ends with.
    private static let practiceTracks = " (Practice Tracks)"

    /// What comes before a mix's label at the end of `text`, opened by
    /// `opening` and closed by `closing`, whichever variant, key and
    /// speed it names: the song's title. The label nearest the end is
    /// the mix's, so a title holding a label's words keeps them. Nil
    /// when no label ends `text`, or nothing comes before it.
    static func title(
        in text: Substring, beforeLabelOpenedBy opening: String, closedBy closing: String
    ) -> String? {
        guard text.hasSuffix(closing) else { return nil }
        let labeled = text.dropLast(closing.count)
        let starts = MixRecipe.all.flatMap { recipe in
            labeled.ranges(of: opening + recipe.name)
                .filter { endsALabel(labeled[$0.upperBound...]) }
                .map(\.lowerBound)
        }
        guard let start = starts.max(), start > labeled.startIndex else { return nil }
        return String(labeled[..<start])
    }

    /// Whether `rest`, what follows a recipe's name in a label, ends it as
    /// ``label`` does: a key in brackets, a speed, both or neither.
    private static func endsALabel(_ rest: Substring) -> Bool {
        rest.wholeMatch(of: /( \[[^\]]*\])?( @[0-9]+%)?/) != nil
    }

    /// Whether `fileName`, one of this variant's files
    /// (``names(_:fileExtension:)``), names the tempo `tempo` gives it at
    /// its speed, or none where there is none: not a mix made before the
    /// song's tempo was set or changed.
    func namesTempo(_ tempo: SongTempo, in fileName: String, fileExtension: String) -> Bool {
        let bpm = tempo.bpm(atSpeed: speed).map { " - \($0) BPM" } ?? ""
        return fileName.hasSuffix(" - \(label)\(bpm).\(fileExtension)")
    }

    /// Whether `fileName`, this variant's file, names `tempo` as an
    /// earlier version did, rounded half to even at this speed, where the
    /// app now says another (``SongTempo/bpm(atSpeed:)``).
    func namesEarlierRounding(
        _ tempo: SongTempo, in fileName: String, fileExtension: String
    )
        -> Bool
    {
        guard let bpm = tempo.bpm else { return false }
        let earlier = Int((bpm * speed).rounded(.toNearestOrEven))
        return earlier != tempo.bpm(atSpeed: speed)
            && fileName.hasSuffix(" - \(label) - \(earlier) BPM.\(fileExtension)")
    }

    /// Whether `fileName` is this variant's file at any tempo or none,
    /// whatever the song's title: one renamed since keeps its mixes.
    public func names(_ fileName: String, fileExtension: String) -> Bool {
        if fileName.hasSuffix(" - \(label).\(fileExtension)") { return true }
        let suffix = " BPM.\(fileExtension)"
        guard fileName.hasSuffix(suffix) else { return false }
        let named = fileName.dropLast(suffix.count)
        guard let tempo = named.range(of: " - ", options: .backwards) else { return false }
        let bpm = named[tempo.upperBound...]
        return !bpm.isEmpty && bpm.allSatisfy(\.isNumber)
            && named[..<tempo.lowerBound].hasSuffix(" - \(label)")
    }
}
