import Foundation
import SwiftData

/// The shape a person chose to play one of a song's chords in, in their
/// setup of it.
@Model
final class ChordShapeChoice {
    /// The identity.
    var id = UUID()
    /// The setup it is part of.
    var setup: SongSetup
    /// The chord, as `Chord(symbol:)` spells it, in the song's own key,
    /// before Key moves it.
    var chordSymbol = ""
    /// The way chosen to play it: a `Voicing` id.
    var voicingID = ""

    /// `voicingID` chosen for the chord `chordSymbol` in `setup`.
    init(setup: SongSetup, chordSymbol: String, voicingID: String) {
        self.setup = setup
        self.chordSymbol = chordSymbol
        self.voicingID = voicingID
    }
}
