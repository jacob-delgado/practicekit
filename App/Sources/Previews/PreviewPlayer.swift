import Foundation
import Library

/// Sample data for the player's previews: a song of 3:24 with a made-up
/// shape for each stem, and its sections.
extension PlayerModel {
    /// The song's length in the previews.
    static let previewSeconds = 204.0

    /// `song` loaded with sample shapes and `sections`.
    static func preview(
        _ song: Song = PreviewLibrary.typicalSong, sections: [SongSection] = previewSections
    ) -> PlayerModel {
        loaded(
            song, problems: LibraryProblems(), stemPeaks: previewStemPeaks,
            durationSeconds: previewSeconds, sections: sections)
    }

    /// Each stem's shape: quieter verses, louder choruses, and a texture of
    /// its own.
    static var previewStemPeaks: [Stem: [Float]] {
        let count = 1_600
        var shapes: [Stem: [Float]] = [:]
        for (index, stem) in Stem.allCases.enumerated() {
            shapes[stem] = (0..<count).map { bucket in
                let along = Double(bucket) / Double(count)
                let swell = 0.55 + 0.3 * sin(along * .pi * 6)
                let texture = 0.15 * sin(Double(bucket) * (0.37 + Double(index) * 0.11))
                return Float(min(max(swell + texture, 0.05), 1) * (1 - Double(index) * 0.15))
            }
        }
        return shapes
    }

    /// Intro to outro, with one chorus still a suggestion and a solo on
    /// rig B.
    static var previewSections: [SongSection] {
        var solo = SongSection(name: "Solo", start: 148, end: 180)
        solo.rigSlot = 1
        return [
            SongSection(name: "Intro", start: 0, end: 12),
            SongSection(name: "Verse", start: 12, end: 48),
            SongSection(name: "Chorus", start: 48, end: 80),
            SongSection(name: "Verse", start: 80, end: 116),
            SongSection(name: "Chorus", start: 116, end: 148, isConfirmed: false),
            solo,
            SongSection(name: "Outro", start: 180, end: 204),
        ]
    }
}
