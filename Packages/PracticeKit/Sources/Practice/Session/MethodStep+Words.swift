import PracticeVocabulary

extension MethodStep {
    /// What a kept step of this kind worked on, in words, beside its
    /// name: "Song A, Chorus", "Spider", "F major, position 3", "G to
    /// D". `song` names the song it played, `section` the part it worked
    /// on, and `itemID` the scale, chord change or warm-up exercise it
    /// kept, by its id. Nil when the name says it all, or when what it
    /// worked on isn't known: a scale changed after the step had runs.
    public func detail(song: String?, section: String?, itemID: String?) -> String? {
        switch self {
        case .tune, .rest:
            nil
        case .hearIt, .coldRun, .song, .review:
            Self.name(ofSong: song, section: section)
        case .eyesClosed:
            Self.name(ofSong: song, section: section).map { "\($0), without looking" }
        case .putBackTogether:
            song.map { "\($0), start to finish" }
        case .partMissedMost:
            Self.name(ofSong: song, section: section, wholeSong: "the part missed most that day")
        case .warmUp:
            itemID.flatMap(WarmUp.init(id:))?.title
        case .scale:
            itemID.flatMap(ScaleStep.init(id:))?.title
        case .scaleFromMemory:
            "\(itemID.flatMap(ScaleStep.init(id:))?.title ?? "The scale"): from memory, then phrases"
        case .chordChanges:
            itemID.flatMap(ChordChange.init(id:))?.name ?? "The song's chords"
        }
    }

    /// "Song A, Chorus", or for the whole song its name, followed by
    /// `wholeSong` when given; nil with no song.
    private static func name(
        ofSong song: String?, section: String?, wholeSong: String? = nil
    ) -> String? {
        song.map { song in
            guard let part = section ?? wholeSong else { return song }
            return "\(song), \(part)"
        }
    }
}
