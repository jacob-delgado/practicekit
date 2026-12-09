import Foundation
import Library
import Theory

/// The song's tuning and the person's capo: playing along in standard
/// tuning, retuning, or the capo that gives the easiest shapes.
extension PlayerModel {
    /// Reads the tuning beside the song, or the first time from the
    /// library's old transpose.txt.
    func loadTuning() {
        let depth = song.relativePath.split(separator: "/").count
        var library = song.folder
        for _ in 0..<depth { library.deleteLastPathComponent() }
        let song = song
        problems.readSongFile("\(song.name)'s tuning") { [weak self] in
            let tuning = try SongTuning.resolve(
                songFolder: song.folder, relativePath: song.relativePath, libraryFolder: library)
            if let self, tuning != songTuning { songTuning = tuning }
        }
    }

    /// The key shift that lets a standard-tuned guitar with the person's
    /// capo play the song's own shapes; nil for drop and open tunings.
    var standardShift: KeyShift? { songTuning.standardShift(capo: yourCapo) }

    /// Shifts the song so the person's standard-tuned guitar matches it.
    func playInStandardTuning() {
        guard let shift = standardShift else { return }
        yourTuning = .standard
        keyShift = min(max(shift, KeyShift.playable.lowerBound), KeyShift.playable.upperBound)
    }

    /// After retuning to the song's tuning: only a difference between the
    /// band's capo and the person's needs shifting.
    func playRetuned() {
        yourTuning = songTuning.tuning
        keyShift = KeyShift(semitones: yourCapo - songTuning.recordedCapo)
    }

    /// The capo fret and open shapes that make the song as heard now
    /// easiest, if its key is known.
    var easiestCapo: (fret: Int, shapes: String)? {
        guard let key = keyGuess else { return nil }
        let tonic = PitchClass(key.tonic + keyShift.semitones)
        guard let advice = Capo.easiest(tonic: tonic, isMinor: key.isMinor) else { return nil }
        let shapes = advice.shapes.name(flats: false) + (key.isMinor ? "m" : "")
        return (advice.fret, shapes)
    }
}
