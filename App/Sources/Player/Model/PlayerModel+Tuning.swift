import Foundation
import Library
import Theory

/// The song's tuning and the person's capo: playing along in standard
/// tuning, retuning, or the capo that gives the easiest shapes.
extension PlayerModel {
    /// Reads the tuning beside the song, or the first time from the
    /// library's old transpose.txt.
    func loadTuning() {
        let (song, file) = (song, SongTuning.url(in: song.folder))
        reads.read("\(song.name)'s tuning", file: file) { [weak self] in
            let saved = try SongTuning.load(from: song.folder)
            guard let self else { return }
            guard let saved else { return tuneByOldRules() }
            if saved != songTuning { songTuning = saved }
        }
    }

    /// The tuning the library's old `transpose.txt` gives a song with none
    /// saved, said apart when it can't be found: the song's own file was
    /// read, so changing its tuning is never refused for it.
    private func tuneByOldRules() {
        let library = song.libraryFolder
        let song = song
        let problem = LibraryProblems.Problem.couldNot(
            "set \(song.name)'s tuning from your library's transpose.txt",
            of: library.appending(path: "transpose.txt"))
        problems.attempt(problem) { [weak self] in
            let tuning = try SongTuning.resolve(
                songFolder: song.folder, relativePath: song.relativePath, libraryFolder: library)
            if let self, tuning != songTuning { songTuning = tuning }
        }
    }

    /// The key shift that lets a standard-tuned guitar with the person's
    /// capo play the band's shapes; nil for drop and open tunings, and
    /// with a capo of the person's own.
    var standardShift: KeyShift? { songTuning.standardShift(capo: yourCapo) }

    /// What to play behind a capo of the person's own, on their guitar as
    /// tuned, the song left in its key: "Play G shapes with capo 2; the
    /// song stays in A." Nil with no capo or the band's.
    var ownShapesAdvice: String? {
        guard songTuning.playsOwnShapes(capo: yourCapo) else { return nil }
        return heardKey.shapesAdvice(capo: yourCapo, tuning: yourTuning)
            ?? "The chords are named as the shapes you play with capo \(yourCapo); the song stays in its key."
    }

    /// Shifts the song so the person's standard-tuned guitar matches it.
    func playInStandardTuning() {
        guard let shift = standardShift else { return }
        yourTuning = .standard
        keyShift = min(max(shift, KeyShift.playable.lowerBound), KeyShift.playable.upperBound)
    }

    /// After retuning to the song's tuning: only the band's capo, on a
    /// guitar without it, needs shifting.
    func playRetuned() {
        yourTuning = songTuning.tuning
        keyShift = songTuning.retunedShift(capo: yourCapo)
    }

    /// The capo fret and open shapes that make the song as heard now
    /// easiest on the person's guitar as tuned, if its key is known: a
    /// guitar tuned down plays shapes that sound lower.
    var easiestCapo: (fret: Int, shapes: String)? {
        guard let key = keyGuess else { return nil }
        let tonic = PitchClass(key.tonic + keyShift.semitones - (yourTuning.shapesOffset ?? 0))
        guard let advice = Capo.easiest(tonic: tonic, isMinor: key.isMinor) else { return nil }
        let shapes = advice.shapes.name(flats: false) + (key.isMinor ? "m" : "")
        return (advice.fret, shapes)
    }

    /// The easiest capo beside the Key control, while the key is shifted
    /// into one that needs a capo for its easiest shapes and the person's
    /// capo isn't there yet. None while a session's step holds Key: that
    /// Key is the run's, not the person's.
    var capoForTheKey: (fret: Int, shapes: String)? {
        guard keptKey == nil, keyShift != .none, let easiest = easiestCapo, easiest.fret > 0,
            easiest.fret != yourCapo
        else { return nil }
        return easiest
    }

    /// Whether the Key control already offers a capo on `fret`, so a guide
    /// that would offer the same says so without a second button.
    func offersBesideKey(capo fret: Int) -> Bool {
        capoForTheKey?.fret == fret
    }
}
