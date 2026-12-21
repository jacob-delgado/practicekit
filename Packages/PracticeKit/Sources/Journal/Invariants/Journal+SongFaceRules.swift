import Foundation
import SwiftData
import Theory

/// The rules of a song's columns that mean one thing together.
extension Journal {
    static var songFaceRules: [InvariantRule] {
        [.face("key", of: SongRecord.self, keyBroken)]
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
