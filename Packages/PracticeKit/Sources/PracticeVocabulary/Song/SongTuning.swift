import Theory

/// How a song was recorded: its guitar tuning, and the capo the band used,
/// as a person said, the same for everyone. Standard with no capo until
/// someone says otherwise.
public struct SongTuning: Hashable, Sendable {
    /// The tuning.
    public var tuning: GuitarTuning
    /// The capo fret the song was played with; 0 for none.
    public var recordedCapo: Int

    /// A song in `tuning`, played with a capo at `recordedCapo`.
    public init(tuning: GuitarTuning = .standard, recordedCapo: Int = 0) {
        self.tuning = tuning
        self.recordedCapo = recordedCapo
    }

    /// Whether a guitar with a capo at `capo` plays shapes of its own: the
    /// capo is on, and not at the band's fret, so the song stays in its key
    /// and its chords are named by the shapes behind the capo. A capo at
    /// the band's fret plays the band's shapes.
    public func playsOwnShapes(capo: Int) -> Bool { capo > 0 && capo != recordedCapo }

    /// The shift that lets a standard-tuned guitar, with no capo or the
    /// band's, play the band's shapes: up a half step for a song a half
    /// step down, down two for one played with capo 2 on a guitar without
    /// one. Nil for drop and open tunings, which only retuning matches,
    /// and with a capo of the person's own (``playsOwnShapes(capo:)``).
    public func standardShift(capo: Int = 0) -> KeyShift? {
        guard !playsOwnShapes(capo: capo), let offset = tuning.offsetFromStandard else {
            return nil
        }
        return KeyShift(semitones: -offset - recordedCapo + capo)
    }

    /// The shift that lets a guitar retuned to the song play the band's
    /// shapes: down by the band's capo on a guitar without one; none with
    /// the band's capo, or with one of the person's own.
    public func retunedShift(capo: Int = 0) -> KeyShift {
        playsOwnShapes(capo: capo) ? .none : KeyShift(semitones: capo - recordedCapo)
    }

    /// The Key shift that has a guitar in `guitar` tuning, with a capo at
    /// `capo`, play the band's shapes: Tuning and Capo's Shift the Song on
    /// a standard-tuned guitar (``standardShift(capo:)``), or what
    /// retuning to the song leaves (``retunedShift(capo:)``). A run with
    /// Key there is in the band's key as that guitar plays it. None when
    /// no shift matches, as for a drop tuning on a standard guitar.
    public func bandsKeyShift(playedIn guitar: GuitarTuning, capo: Int) -> KeyShift {
        if guitar == tuning { return retunedShift(capo: capo) }
        if guitar == .standard { return standardShift(capo: capo) ?? .none }
        return .none
    }

    /// Whether a guitar in `guitar` tuning, its capo at `capo`, plays the
    /// record's part where the band played it, with the song moved by
    /// `shift`: the capo on at the band's fret, and Key where it has that
    /// guitar play the band's shapes (``bandsKeyShift(playedIn:capo:)``),
    /// as Shift the Song leaves it on a standard-tuned guitar. A capo of
    /// the person's own, none, or Key moved off that plays something else.
    public func playsTheRecordsPart(
        on guitar: GuitarTuning, capo: Int, shiftedBy shift: KeyShift
    ) -> Bool {
        capo > 0 && !playsOwnShapes(capo: capo)
            && shift == bandsKeyShift(playedIn: guitar, capo: capo)
    }

    /// The tuning and capo a guitar needs to play the band's shapes along
    /// with the song moved by `shift`, as Key was saved: standard, with a
    /// capo for what the move adds, wherever Key makes up for the song's
    /// tuning (an E♭-standard song moved up 2 is standard with capo 1);
    /// otherwise the song's tuning, with the band's capo moved with the
    /// song. No capo where it would sit below the nut or past fret 12:
    /// shapes of the person's own, then.
    public func guitar(playing shift: KeyShift) -> GuitarSetup {
        let frets = GuitarSetup.capoFrets
        if let standard = standardShift(), frets.contains(shift.semitones - standard.semitones) {
            return GuitarSetup(capo: shift.semitones - standard.semitones)
        }
        let capo = recordedCapo + shift.semitones
        return GuitarSetup(tuning: tuning, capo: frets.contains(capo) ? capo : 0)
    }

    /// What ``standardShift(capo:)`` makes up for, as a sentence: "The song
    /// is in E♭ standard (half step down) and the band's capo is at fret
    /// 2.", naming `song` when given, as among other songs: "In Harbor
    /// Road, the band's capo is at fret 2." A capo at the band's fret
    /// cancels it and goes unsaid. Nil when the song needs no shift, or a
    /// shift can't match it.
    public func standardShiftReason(capo: Int = 0, naming song: String? = nil) -> String? {
        guard let shift = standardShift(capo: capo), shift != .none else { return nil }
        let bandsCapo = "the band's capo is at fret \(recordedCapo)"
        let sentence =
            switch (tuning != .standard, recordedCapo != capo) {
            case (true, let withCapo):
                "\(song ?? "The song") is in \(tuning.name)" + (withCapo ? " and \(bandsCapo)" : "")
            case (false, _):
                song.map { "In \($0), \(bandsCapo)" }
                    ?? "The band's capo is at fret \(recordedCapo)"
            }
        return sentence + "."
    }

    /// Why Key moves to the band's key on a guitar in `guitar` tuning with
    /// a capo at `capo` (``bandsKeyShift(playedIn:capo:)``), and what that
    /// guitar does there: "The band tuned to E♭ standard (half step down):
    /// keep your guitar in standard tuning." Nil where Key needn't move.
    public func bandsKeyReason(playedIn guitar: GuitarTuning, capo: Int) -> String? {
        guard bandsKeyShift(playedIn: guitar, capo: capo) != .none else { return nil }
        var why: [String] = []
        var does: [String] = []
        if guitar != tuning {
            why.append("tuned to \(tuning.name)")
            does.append(
                "keep your guitar in \(guitar == .standard ? "standard tuning" : guitar.name)")
        }
        // A capo of the person's own leaves Key alone, and one at the
        // band's fret moves nothing: only the band's, missing, is why.
        if recordedCapo > 0, capo == 0 {
            why.append("played with a capo on fret \(recordedCapo)")
            does.append("play without a capo")
        }
        return "The band \(why.joined(separator: " and ")): \(does.joined(separator: " and "))."
    }
}
