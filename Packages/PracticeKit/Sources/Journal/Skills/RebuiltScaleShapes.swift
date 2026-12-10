import Foundation
import SwiftData

/// The seven-note scales' numbered positions, as they were before each
/// was rebuilt from three notes a string into its major or minor
/// pentatonic's box with two notes more. Positions 1 to 5 kept their
/// names and 6 and 7 went, so progress saved under those names is on
/// shapes the person never played: the journal forgets it once, and a
/// backup from before brings none of it back. The open position didn't
/// change, nor did the pentatonic scales' and the blues'.
enum RebuiltScaleShapes {
    /// The name the journal's one-time tidy goes by.
    static let tidyName = "forgetRebuiltScaleShapes"

    /// The seven-note scale types, as the scale path named them then.
    private static let sevenNoteTypes: Set<Substring> = [
        "major", "naturalMinor", "lydian", "mixolydian", "dorian", "phrygian",
    ]

    /// Whether `scaleID`, as the scale path names one ("0-major-1"), is a
    /// rebuilt shape.
    static func contains(_ scaleID: String) -> Bool {
        let parts = scaleID.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, Int(parts[0]) != nil, sevenNoteTypes.contains(parts[1]),
            let number = Int(parts[2])
        else { return false }
        return (1...7).contains(number)
    }
}

extension Journal {
    /// Forgets everyone's progress on the rebuilt shapes: the parts of
    /// their gates passed, when, and the runs from memory. Sessions and
    /// their steps stay, as what was played.
    func forgetRebuiltScaleShapes() throws {
        for progress in try context.fetch(FetchDescriptor<ScaleProgress>())
        where RebuiltScaleShapes.contains(progress.scaleID) {
            context.delete(progress)
        }
        for pass in try context.fetch(FetchDescriptor<GatePartPass>())
        where RebuiltScaleShapes.contains(pass.scaleID) {
            context.delete(pass)
        }
        for run in try context.fetch(FetchDescriptor<ScaleColdRun>())
        where RebuiltScaleShapes.contains(run.scaleID) {
            context.delete(run)
        }
    }
}

extension JournalArchive {
    /// The first version made since the shapes were rebuilt.
    static let rebuiltScaleShapesVersion = 2

    /// This backup as it restores: one from before the shapes were rebuilt
    /// without its progress on them.
    var restorable: JournalArchive {
        guard version < Self.rebuiltScaleShapesVersion else { return self }
        var archive = self
        archive.scales.removeAll { RebuiltScaleShapes.contains($0.scaleID) }
        archive.gatePartPasses.removeAll { RebuiltScaleShapes.contains($0.scaleID) }
        archive.scaleColdRuns.removeAll { RebuiltScaleShapes.contains($0.scaleID) }
        return archive
    }
}
