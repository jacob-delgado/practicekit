import Audio
import Foundation

/// One file export makes for a song: a recipe at a speed and a
/// transposition, named as `make_practice_tracks.py` named it.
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

    /// The tempo at this speed, rounded as Python rounds (half to even).
    public func beatsPerMinute(from tempo: Double) -> Int {
        Int((tempo * speed).rounded(.toNearestOrEven))
    }

    /// `<title> - <label> - 120 BPM.m4a`, or without the tempo when unknown
    /// (``MixFileName``).
    public func fileName(title: String, tempo: Double?, fileExtension: String) -> String {
        MixFileName.name(
            title: title, label: label, bpm: tempo.map(beatsPerMinute(from:)),
            fileExtension: fileExtension)
    }

    /// `<title> [<label>] (120 BPM)`, the title tag.
    public func title(song title: String, tempo: Double?) -> String {
        let bpm = tempo.map { " (\(beatsPerMinute(from: $0)) BPM)" } ?? ""
        return "\(title) [\(label)]\(bpm)"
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
