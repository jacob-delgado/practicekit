import Analysis
import Audio
import AudioEngine
import Library
import Theory

/// Where the search for a song's beats is, which runs once its stems load.
enum BeatSearch {
    case underWay
    case found
    /// The search ended without beats: the drums are silent or too loose
    /// to follow.
    case noneFound
}

/// The click on the beats found, and its bar.
extension PlayerModel {
    /// Whether the song's beats were found, so it can have a click.
    var hasBeats: Bool { beatSearch == .found }

    /// Beats in a bar, as the person chooses them.
    var beatsPerBar: Int {
        get { bar.beats }
        set { bar.choose(beats: newValue) }
    }

    /// Moves the click's accent to the next click, around the bar.
    func moveAccent() { bar.moveAccent() }
}

/// What the player works out from a song's sound once its stems load: where
/// the beats fall (for a click locked to them, at the song's tempo) and a
/// guess at the key.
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
        // A key the person chose stays: only what was heard is replaced.
        if let key {
            keep(
                heard: ModalScale(
                    home: PitchClass(key.tonic), mode: key.isMinor ? .aeolian : .ionian))
        }
        readKey()
        guard let grid, let rhythm = stems[.drums] ?? stems[.other], grid.beats.count > 1 else {
            beatSearch = .noneFound
            return
        }
        // Clicked on to the song's end, so a click that's on is heard.
        let beats = BeatList(
            frames: grid.beats.map { Int(($0 * rhythm.sampleRate).rounded()) },
            continuingTo: rhythm.frameCount)
        player.use(beats)
        songClick.beats = beats
        beatSearch = .found
        beatStrengths = grid.strengths
        beatTimes = grid.beats
        foundBeatsBPM = grid.tempoBPM
        chordLane.beats = grid.beats
        tabLane.beats = grid.beats
    }

    /// Which of the beats found the click plays: those at the tempo tried
    /// in Song Tempo, or the song's confirmed full speed, when that is a
    /// third, half, twice or three times their tempo, a thinned click from
    /// the beats struck hardest; or else the beats as found. An estimated
    /// tempo is a second guess at the same beats, so until it's confirmed
    /// the click keeps to the beats found. The chord lane and tab keep to
    /// the beats found.
    var clickGrid: ClickGrid {
        let fullSpeed = tempoTried ?? (song.info.isTempoConfirmed ? song.info.fullSpeedBPM : nil)
        return ClickGrid(fullSpeedBPM: fullSpeed, foundBPM: foundBeatsBPM)
            .startingOnStrongest(of: beatStrengths)
    }

    /// The click plays the beats its grid picks now that the song's tempo
    /// changed from `old`'s, and its bar follows the change onto a waltz
    /// or off one (``ClickBar/follow(from:to:)``): only as the tempo
    /// changes, not as the song opens, so a bar chosen after stays. Before
    /// the beats are found, which grid either tempo clicks isn't known
    /// yet: the bar follows once they are.
    func regrid(from old: Song) {
        player?.clickGrid = clickGrid
        guard foundBeatsBPM != nil else {
            if songAwaitingBeats == nil { songAwaitingBeats = old }
            return
        }
        bar.follow(from: savedGrid(of: old), to: savedGrid(of: song))
    }

    /// The click plays the beats just found, and its bar follows a change
    /// of tempo made while they were still to be found.
    func beatsFound() {
        player?.clickGrid = clickGrid
        guard foundBeatsBPM != nil, let old = songAwaitingBeats else { return }
        songAwaitingBeats = nil
        bar.follow(from: savedGrid(of: old), to: savedGrid(of: song))
    }

    /// The click's grid for `song`'s saved tempo: not one only tried in
    /// Song Tempo, which may yet be cancelled.
    private func savedGrid(of song: Song) -> ClickGrid {
        ClickGrid(
            fullSpeedBPM: song.info.isTempoConfirmed ? song.info.fullSpeedBPM : nil,
            foundBPM: foundBeatsBPM)
    }

    /// The confirmed tempo at the current speed, when the click doesn't play
    /// it: it plays the beats found, or a share of them, more than a BPM
    /// off at full speed. Nil when it plays it, or the tempo isn't
    /// confirmed. Of the tempo saved, not one tried in Song Tempo.
    var tempoTheClickMisses: Int? {
        guard song.info.isTempoConfirmed, let fullSpeed = song.info.fullSpeedBPM,
            let foundBeatsBPM
        else { return nil }
        guard !ClickGrid.canPlay(fullSpeed, onBeatsAt: foundBeatsBPM) else {
            return nil
        }
        return Int((Double(fullSpeed) * speed).rounded())
    }

    /// The click's tempo as it plays: the beats it plays at the current
    /// speed, so what the bar says is what is heard.
    var clickTempoBPM: Int? {
        foundBeatsBPM.map { Int((clickGrid.tempoBPM(ofFound: $0) * speed).rounded()) }
    }

    /// Keeps the key heard in the song beside it, with any the person
    /// chose. A key file that can't be read isn't saved over; a damaged one
    /// is set aside, and the key heard is kept the next time the song opens.
    private func keep(heard: ModalScale) {
        let (folder, problems, name) = (song.folder, problems, song.name)
        let file = SongKey.url(in: folder)
        problems.readSongFile("\(name)'s key", file: file) {
            var songKey = try SongKey.load(from: folder) ?? SongKey(heard: nil)
            songKey.heard = heard
            let changed = songKey
            problems.attempt(.notSaved("\(name)'s key", of: file)) {
                try changed.save(to: folder)
            }
        }
    }

    /// Reads the song's likely key again: the one the person chose, or
    /// else the one its chords and sound suggest. Only shown: a key file
    /// that can't be read was said as it was read.
    func readKey() {
        likelyKey = SongKey.likely(forSongIn: song.folder)
        isKeyChosen = SongFile.peek(SongKey.self, from: SongKey.url(in: song.folder))?.chosen != nil
    }

    /// "Probably G Mixolydian", or "Key: G Mixolydian" once chosen.
    var keyLine: String? {
        likelyKey.map { isKeyChosen ? "Key: \($0.everydayName)" : "Probably \($0.everydayName)" }
    }
}
