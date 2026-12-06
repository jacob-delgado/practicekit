import Analysis
import Audio
import AudioEngine
import Library
import Theory

/// What the player works out from a song's sound once its stems load: where
/// the beats fall (for a click locked to them) and a guess at the key.
extension PlayerModel {
    /// Finds the beats in the drums and the key in the bass and guitar, off
    /// the main actor, and hands the beats to the engine once.
    func analyze(_ stems: [Stem: AudioSamples], into player: PracticePlayer) async {
        let (grid, key) = await Task.detached(priority: .utility) {
            let rhythm = stems[.drums] ?? stems[.other]
            let harmony = [stems[.bass], stems[.other]].compactMap { $0 }
            let mixed = harmony.first.map { first in
                AudioSamples(channels: harmony.flatMap(\.channels), sampleRate: first.sampleRate)
            }
            return (rhythm.flatMap(BeatTracker.track), mixed.flatMap(KeyFinder.estimate))
        }.value
        keyGuess = key
        // Kept beside the song, so Theory and Cards can list songs by key.
        if let key {
            let (songKey, folder) = (SongKey(tonic: key.tonic, isMinor: key.isMinor), song.folder)
            problems.attempt(.notSaved("the song's key", of: folder)) {
                try songKey.save(to: folder)
            }
        }
        guard let grid, let rate = stems[.drums]?.sampleRate ?? stems[.other]?.sampleRate,
            grid.beats.count > 1
        else { return }
        player.use(BeatList(frames: grid.beats.map { Int(($0 * rate).rounded()) }))
        hasBeats = true
        chordLane.beats = grid.beats
        tabLane.beats = grid.beats
    }

    /// "Probably G major", spelled as the key is written.
    static func describe(_ key: KeyEstimate) -> String {
        let name =
            key.isMinor
            ? Key(PitchClass(key.tonic + 3)).relativeMinorName + " minor"
            : Key(PitchClass(key.tonic)).name
        return "Probably \(name)"
    }
}
