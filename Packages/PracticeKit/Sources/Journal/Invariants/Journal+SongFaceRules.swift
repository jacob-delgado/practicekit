import Foundation
import SwiftData
import Theory

/// The rules of a song's columns that mean one thing together.
extension Journal {
    static var songFaceRules: [InvariantRule] {
        [
            .face("key", of: SongRecord.self, keyBroken),
            .face("tuning", of: SongRecord.self, tuningBroken),
        ]
    }

    /// The tuning is one this build names, and the band's capo is on the
    /// neck: none, or a fret up to the 12th.
    private static var tuningBroken: [Predicate<SongRecord>] {
        let tunings = GuitarTuning.allCases.map(\.rawValue)
        return [
            #Predicate { !tunings.contains($0.guitarTuningValue) },
            #Predicate { $0.recordedCapo < 0 || $0.recordedCapo > 12 },
        ]
    }

    /// Each key, heard or chosen, is a home from 0 to 11 with a mode's
    /// raw value, or neither.
    private static var keyBroken: [Predicate<SongRecord>] {
        let modes: [String?] = Mode.allCases.map(\.rawValue)
        return [
            #Predicate { ($0.heardKeyHome == nil) != ($0.heardKeyModeValue == nil) },
            #Predicate { ($0.chosenKeyHome == nil) != ($0.chosenKeyModeValue == nil) },
            #Predicate { ($0.heardKeyHome ?? 0) < 0 || ($0.heardKeyHome ?? 0) > 11 },
            #Predicate { ($0.chosenKeyHome ?? 0) < 0 || ($0.chosenKeyHome ?? 0) > 11 },
            #Predicate { $0.heardKeyModeValue != nil && !modes.contains($0.heardKeyModeValue) },
            #Predicate { $0.chosenKeyModeValue != nil && !modes.contains($0.chosenKeyModeValue) },
        ]
    }
}
