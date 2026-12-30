import PracticeVocabulary

extension SongTempo {
    /// The tempo as Song Tempo corrects it: the full speed, and the tempo
    /// found, each in whole BPM, which every correction is worked out
    /// from.
    public var correctable: CorrectableTempo {
        CorrectableTempo(fullSpeed: fullSpeedBPM, found: foundBPM.map { Int($0.rounded()) })
    }

    /// The tempo corrected by `correction`, from the tempo found in whole
    /// BPM, and so confirmed; nil when `correction` needs a tempo found
    /// and none was.
    public func correcting(_ correction: TempoCorrection) -> SongTempo? {
        correctable.tempo(of: correction).map {
            SongTempo(foundBPM: foundBPM, confirmedBPM: Double($0))
        }
    }

    /// Whether a song with this tempo takes `bpm`, the tempo of the beats
    /// found in its drums, as the tempo found in it: only with no tempo at
    /// all, neither found nor given, and only a tempo a song's beat can
    /// have (``TempoCorrection/songTempos``), as import keeps.
    public func takes(beatsTempo bpm: Double) -> Bool {
        self.bpm == nil && TempoCorrection.songTempos.contains(bpm)
    }

    /// The tempo confirmed as it is.
    public func confirming() -> SongTempo {
        SongTempo(foundBPM: foundBPM, confirmedBPM: bpm)
    }
}
