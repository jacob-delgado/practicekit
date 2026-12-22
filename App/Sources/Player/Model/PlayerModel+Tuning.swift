import Foundation
import Journal
import Library
import PracticeVocabulary
import Theory

/// The song's tuning and the person's capo: playing along in standard
/// tuning, retuning, or the capo that gives the easiest shapes.
extension PlayerModel {
    /// Keeps `tuning` as how the song was recorded, for everyone: the
    /// player shows it at once, and the library, read again, gives every
    /// window's player and setlist the same.
    func keep(_ tuning: SongTuning) {
        guard tuning != song.facts.tuning else { return }
        song = song.setting(\.tuning, to: tuning)
        let (journal, id) = (journal, song.id)
        problems.attempt(.notSaved("\(song.name)'s tuning")) {
            try journal.setTuning(tuning, ofSong: id)
            NotificationCenter.default.post(name: .libraryChanged, object: nil)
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

    /// Whether advice may offer a capo: not while a session's step holds
    /// Key, which is the run's, not the person's.
    var offersACapo: Bool { keptKey == nil }

    /// The key the capo advice is for: the one Key shows, as chosen or
    /// else as its chords and sound suggest, so the advice never
    /// contradicts it; the sound's guess alone only until that key is
    /// read.
    private var keyAdvisedIn: ModalScale? { likelyKey ?? keyGuess?.scale }

    /// The capo fret and open shapes that make the song as heard now
    /// easiest on the person's guitar as tuned, if its key is known
    /// (``keyAdvisedIn``). None while a step holds Key (``offersACapo``).
    var easiestCapo: (fret: Int, shapes: String)? {
        guard offersACapo, let key = keyAdvisedIn else { return nil }
        return Capo.easiest(for: key, movedBy: keyShift, in: yourTuning)
    }

    /// The capo to offer, easier on the person's guitar as tuned than
    /// theirs is now, no capo among the frets weighed
    /// (``Capo/easier(than:for:movedBy:in:)``); nil while theirs
    /// is as easy, or the key isn't known. None while a step holds Key
    /// (``offersACapo``).
    var easierCapo: (fret: Int, shapes: String)? {
        guard offersACapo, let key = keyAdvisedIn else { return nil }
        return Capo.easier(than: yourCapo, for: key, movedBy: keyShift, in: yourTuning)
    }

    /// Tuning and Capo's line of the easiest capo, which the chord lane
    /// also says beside the move it offers: "Easiest with capo 3: G
    /// shapes.", "Easiest with no capo: G shapes." Where a move is offered
    /// (``easierCapo``), the move, which the button beside the line makes,
    /// called easier where it isn't the easiest: a capo up to the
    /// 7th is moved only to shapes as easy as its own or easier, so a
    /// song in A behind capo 7 reads "Easier with capo 2: G shapes.";
    /// and after it, what the move leaves where the person's capo is the
    /// band's (``bandsPartLeft``). Where none is and the person's capo
    /// isn't the easiest, which the advice leaves on, that capo and its
    /// shapes: "Keep your capo on fret 2: G shapes." Nil where
    /// ``easiestCapo`` is.
    var easiestCapoSaid: String? {
        guard let easiest = easiestCapo else { return nil }
        if let easier = easierCapo {
            let move = easier.fret == easiest.fret ? Self.easiest(easier) : Self.easier(easier)
            return [move, bandsPartLeft].compactMap(\.self).joined(separator: " ")
        }
        if yourCapo != easiest.fret, let key = keyAdvisedIn,
            let shapes = HeardKey(recorded: key, shift: keyShift)
                .shapes(behindCapo: yourCapo, in: yourTuning)
        {
            return "Keep your capo on fret \(yourCapo): \(shapes) shapes."
        }
        return Self.easiest(easiest)
    }

    /// "Easiest with capo 3: G shapes.", "Easiest with no capo: G shapes."
    private static func easiest(_ capo: (fret: Int, shapes: String)) -> String {
        capo.fret == 0
            ? "Easiest with no capo: \(capo.shapes) shapes."
            : "Easiest with capo \(capo.fret): \(capo.shapes) shapes."
    }

    /// "Easier with capo 2: G shapes.", "Easier with no capo: G shapes."
    private static func easier(_ capo: (fret: Int, shapes: String)) -> String {
        capo.fret == 0
            ? "Easier with no capo: \(capo.shapes) shapes."
            : "Easier with capo \(capo.fret): \(capo.shapes) shapes."
    }

    /// What a move of the person's capo leaves where it is the band's,
    /// whose shapes a tab or chord sheet of the record writes: the
    /// record's own part, played there. "The record's part is played at
    /// capo 7." Only while the guitar plays that part along with the song
    /// (``SongTuning/playsTheRecordsPart(on:capo:shiftedBy:)``): Key at the
    /// band's key for it, as Shift the Song leaves it. Nil with no capo,
    /// one of the person's own, or Key moved off.
    private var bandsPartLeft: String? {
        guard songTuning.playsTheRecordsPart(on: yourTuning, capo: yourCapo, shiftedBy: keyShift)
        else { return nil }
        return "The record's part is played at capo \(yourCapo)."
    }

    /// The easier capo beside the Key control, while the key is shifted.
    var capoForTheKey: (fret: Int, shapes: String)? {
        keyShift == .none ? nil : easierCapo
    }

    /// What the button that sets the capo to `fret` says: "Use Capo 3",
    /// or for none, "Take Capo Off".
    static func capoAction(_ fret: Int) -> String {
        fret == 0 ? "Take Capo Off" : "Use Capo \(fret)"
    }

    /// Whether the Key control already offers a capo on `fret`, so a guide
    /// that would offer the same says so without a second button.
    func offersBesideKey(capo fret: Int) -> Bool {
        capoForTheKey?.fret == fret
    }
}
