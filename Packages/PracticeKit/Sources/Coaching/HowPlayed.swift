import Journal
import Practice
import PracticeVocabulary
import Theory

/// How a run was played, or the step's song plays: its tempo at the
/// player's speed and the song's own (full speed), when known, whether the
/// song's guitar part was heard, how far Key moved it, what of the song it
/// covers, and whether it was to the song or the click alone.
public struct HowPlayed: Equatable, Sendable {
    /// What a run is played along to.
    public enum Backing: Equatable, Sendable {
        /// The song's tracks.
        case song
        /// The click alone, the song's tracks gone: not the song's run.
        case clickAlone
    }

    /// The tempo at the player's speed.
    public var tempoBPM: Int?
    /// The song's own tempo.
    public var fullSpeedBPM: Int?
    /// Whether the song's tempo is known or only estimated, which says
    /// the tempos with "about".
    public var tempoCertainty: TempoCertainty
    /// Whether the song's guitar part was heard, or left to the person.
    public var guitar: GuitarPart
    /// How far Key moves the song from its recorded key.
    public var keyShift: KeyShift
    /// Where Key plays the band's key on the person's guitar: the move
    /// that makes up for the song's tuning or capo
    /// (`SongTuning.bandsKeyShift`), or none.
    public var bandsKey: KeyShift
    /// What of the song it covers.
    public var covering: PlayedStretch
    /// What it is played along to.
    public var backing: Backing
    /// How long the whole song plays at the player's speed, once loaded.
    public var wholeRunSeconds: Double?
    /// How long the whole song plays at full speed, once loaded.
    public var songSeconds: Double?

    /// Played at `tempoBPM` of `fullSpeedBPM`, a song's tempo
    /// `tempoCertainty`, with the guitar `guitar`, Key moved by
    /// `keyShift`, over `covering`, along to `backing`; the whole song
    /// lasting `wholeRunSeconds` at that speed and `songSeconds` at full
    /// speed. With nothing said, the whole song to its tracks, its tempo
    /// known, its guitar heard, in its own key.
    public init(
        tempoBPM: Int? = nil, fullSpeedBPM: Int? = nil, tempoCertainty: TempoCertainty = .known,
        guitar: GuitarPart = .heard,
        keyShift: KeyShift = .none, bandsKey: KeyShift = .none,
        covering: PlayedStretch = .wholeSong,
        backing: Backing = .song, wholeRunSeconds: Double? = nil, songSeconds: Double? = nil
    ) {
        self.tempoBPM = tempoBPM
        self.fullSpeedBPM = fullSpeedBPM
        self.tempoCertainty = tempoCertainty
        self.guitar = guitar
        self.keyShift = keyShift
        self.bandsKey = bandsKey
        self.covering = covering
        self.backing = backing
        self.wholeRunSeconds = wholeRunSeconds
        self.songSeconds = songSeconds
    }

    /// "clean at 72 of 92 BPM", "not clean, at full speed (92 BPM), with
    /// the song's guitar off": the song's, not the one in the person's
    /// hands, which they'd otherwise turn down; "clean at 80 BPM, to the
    /// click alone". Played with Key moved, how far: "clean at 72 of 92
    /// BPM, with Key a half step up", which isn't the song in the band's
    /// key; nothing of Key where it makes up for the song's tuning. Its
    /// tempo "about" while the song's is estimated: "clean at about 72 of
    /// 92 BPM".
    public func said(_ rep: Rep) -> String {
        let tempo = rep.said(atBPM: tempoBPM, fullSpeedBPM: fullSpeedBPM, certainty: tempoCertainty)
        switch backing {
        case .clickAlone: return tempo + ", to the click alone"
        case .song:
            return tempo + (keyOffTheBands.said.map { ", with Key \($0)" } ?? "")
                + (guitar == .silent ? ", with the song's guitar off" : "")
        }
    }

    /// A review's run through played so, rated `rating`, as the session
    /// says it as it happens: the journal's words
    /// (``StepTally/RunThrough/line``), its tempo said as a run's is
    /// (``Rep/tempo(_:fullSpeedBPM:certainty:)``), "about" while the
    /// song's is estimated, as its prompt says it: "once through at full
    /// speed (about 92 BPM), the song's guitar off: miss, kept going".
    public func said(_ rating: ReviewRun.Rating) -> String {
        StepTally.RunThrough(
            rating, tempoBPM: tempoBPM, fullSpeedBPM: fullSpeedBPM, isGuitarOff: guitar == .silent
        ).line { Rep.tempo($0, fullSpeedBPM: $1, certainty: tempoCertainty) }
    }

    /// Whether Key played the band's key on the person's guitar.
    public var isInTheBandsKey: Bool { keyShift.isTheBandsKey(matching: bandsKey) }

    /// How far Key moved the song off the band's key, as the journal
    /// keeps a run's Key: none in the band's key on the person's guitar,
    /// so a run moved only to make up for the song's tuning counts.
    public var keyOffTheBands: KeyShift { isInTheBandsKey ? .none : keyShift }

    /// Whether it was played as a day toward playing the song alone: the
    /// whole song, to its tracks, not a loop, as the journal's rule asks
    /// of a cold run (`PlayingAlone`), in the band's key on the person's
    /// guitar (``isInTheBandsKey``).
    public var triesAlone: Bool {
        guard backing == .song, covering == .wholeSong, let tempoBPM, let fullSpeedBPM else {
            return false
        }
        return PlayingAlone.isTried(
            atBPM: tempoBPM, fullSpeedBPM: fullSpeedBPM, guitar: guitar,
            offTheBandsKey: !isInTheBandsKey)
    }

    /// What a run played so covered, as the journal keeps it: the click
    /// alone is none of the song's stretches.
    public var coverage: RepCoverage {
        switch backing {
        case .song: covering.coverage
        case .clickAlone: .clickAlone
        }
    }
}

extension PlayedStretch {
    /// What a run over it covered, as the journal keeps it.
    public var coverage: RepCoverage {
        switch self {
        case .wholeSong: .wholeSong
        case .section(let id, let name, _): .section(id: id, name: name)
        case .loop: .loop
        }
    }

    /// The loop a run over it was played over, as the journal keeps it;
    /// nil over the whole song. A section's runs go on by its identity,
    /// not its edges, so its loop needs no leeway.
    public var loop: RepLoop? {
        switch self {
        case .wholeSong: nil
        case .section(_, _, let loop): RepLoop(seconds: loop, leeway: 0)
        case .loop(let passage): RepLoop(seconds: passage.seconds, leeway: passage.leeway)
        }
    }
}

extension HowPlayed {
    /// What a run played so keeps in a step of `kind`: in a step that
    /// plays a song, its share of the song's full speed as shown (its BPM
    /// over the full speed's), to the click alone too, so it reads back
    /// as it showed and anew once the tempo is corrected; in any other,
    /// the metronome's `clickBPM`. Unmeasured with neither known.
    public func repTempo(in kind: StepKind, clickBPM: Int?) -> RepTempo {
        guard kind.playsSong else { return clickBPM.map { .metronome(bpm: $0) } ?? .unmeasured }
        guard let tempoBPM, let fullSpeedBPM, fullSpeedBPM > 0 else { return .unmeasured }
        return .song(speed: Double(tempoBPM) / Double(fullSpeedBPM))
    }
}
