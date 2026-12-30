import Analysis
import Audio
import AudioEngine
import Foundation
import Journal
import Library
import PracticeVocabulary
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

    /// Where the click's bars start in the song, as it counts in and the
    /// waveform draws them; none until the beats are found.
    var barStarts: [Double] {
        clickGrid.barStarts(onBeatsAt: beatTimes, of: bar)
    }

    /// Shows the suggested sections on the click's bars as they are now,
    /// and has the loop measured by them again, a loop reaching a bar
    /// past a section's edges being its: as the bar, the beats found or
    /// the click's tempo change.
    func barsChanged() {
        sectionLane.show(onBars: barStarts, songSeconds: durationSeconds)
        followLoop()
    }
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
        #if DEBUG
            await Self.waitIfTheTestAsksForTheBeatsLate()
        #endif
        keyGuess = key
        // Kept beside the song, so Theory and Cards can list songs by key.
        // A key the person chose stays: only what was heard is replaced.
        if let key {
            keep(heard: key.scale)
        }
        readKey()
        guard let grid, grid.beats.count > 1 else {
            beatSearch = .noneFound
            return
        }
        songClick.beats = player.useBeats(atSeconds: grid.beats)
        beatSearch = .found
        beatStrengths = grid.strengths
        beatTimes = grid.beats
        foundBeatsBPM = grid.tempoBPM
        if let tempo = grid.tempoBPM { keep(foundTempo: tempo) }
        chordLane.beats = grid.beats
        tabLane.beats = grid.beats
    }

    #if DEBUG
        /// Under UI test, five seconds more before what was found is
        /// handed over (`PRACTICEKIT_UI_TEST_BEATS=late`), as a long song
        /// takes on a slower Mac: a test sees the player finding the
        /// tempo, however soon the search would end.
        private static func waitIfTheTestAsksForTheBeatsLate() async {
            guard ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_BEATS"] == "late"
            else { return }
            do {
                try await Task.sleep(for: .seconds(5))
            } catch {
                // The song closed: what was found is handed to nothing.
            }
        }
    #endif

    /// Which of the beats found the click plays: those at the tempo tried
    /// in Song Tempo, or the song's confirmed full speed, when that is a
    /// third, half, twice or three times their tempo, a thinned click from
    /// the beats struck hardest; or else the beats as found. An estimated
    /// tempo is a second guess at the same beats, so until it's confirmed
    /// the click keeps to the beats found. The chord lane and tab keep to
    /// the beats found.
    var clickGrid: ClickGrid {
        let fullSpeed = tempoTried ?? (song.tempo.isConfirmed ? song.tempo.fullSpeedBPM : nil)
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
        barsChanged()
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
        barsChanged()
        guard foundBeatsBPM != nil, let old = songAwaitingBeats else { return }
        songAwaitingBeats = nil
        bar.follow(from: savedGrid(of: old), to: savedGrid(of: song))
    }

    /// The click's grid for `song`'s saved tempo: not one only tried in
    /// Song Tempo, which may yet be cancelled.
    private func savedGrid(of song: Song) -> ClickGrid {
        ClickGrid(
            fullSpeedBPM: song.tempo.isConfirmed ? song.tempo.fullSpeedBPM : nil,
            foundBPM: foundBeatsBPM)
    }

    /// The confirmed tempo at the current speed, when the click doesn't play
    /// it: it plays the beats found, or a share of them, more than a BPM
    /// off at full speed. Nil when it plays it, or the tempo isn't
    /// confirmed. Of the tempo saved, not one tried in Song Tempo.
    var tempoTheClickMisses: Int? {
        guard song.tempo.isConfirmed, let fullSpeed = song.tempo.fullSpeedBPM,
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

    /// Keeps the key heard in the song for everyone, beside any a person
    /// chose, which the journal keeps apart: Theory, Cards and setlists
    /// list the song by it.
    private func keep(heard: ModalScale) {
        guard song.facts.key.heard != heard else { return }
        song = song.setting(\.key.heard, to: heard)
        let (journal, id) = (journal, song.id)
        problems.attempt(.notSaved("\(song.name)'s key")) {
            try journal.keepHeardKey(heard, ofSong: id)
            NotificationCenter.default.post(name: .libraryChanged, object: nil)
        }
    }

    /// Keeps the tempo of the beats found as the song's, found, where it
    /// has no tempo at all (`SongTempo.takes(beatsTempo:)`): the song's
    /// tempo row, the bar and an export's names then read one tempo, an
    /// estimate until a person confirms one.
    /// The tempo shows here only once it is saved, so this window never
    /// reads a tempo the others don't, and every window reads the library
    /// again only when it changed.
    private func keep(foundTempo bpm: Double) {
        guard song.tempo.takes(beatsTempo: bpm) else { return }
        let (journal, id) = (journal, song.id)
        problems.attempt(.notSaved("\(song.name)'s tempo")) { [weak self] in
            guard try journal.keepFoundTempo(bpm, ofSong: id), let self else { return }
            song = song.setting(\.tempo.foundBPM, to: bpm)
            NotificationCenter.default.post(name: .libraryChanged, object: nil)
        }
    }

    /// Reads the song's likely key again: the one a person chose, or else
    /// the one its chords, typed or found, and its sound suggest.
    func readKey() {
        let (journal, id) = (journal, song.id)
        problems.attempt(.notRead("\(song.name)'s chords")) { [weak self] in
            let typed = try journal.progression(of: id)
            let found = try journal.chordTimeline(of: id)?.changes.map(\.chord) ?? []
            guard let self else { return }
            likelyKey = song.facts.key.likely(typed: typed, found: found)
        }
        isKeyChosen = song.facts.key.chosen != nil
    }

    /// "Probably G Mixolydian", or "Key: G Mixolydian" once chosen.
    var keyLine: String? {
        likelyKey.map { isKeyChosen ? "Key: \($0.everydayName)" : "Probably \($0.everydayName)" }
    }
}

extension KeyEstimate {
    /// The key heard, as a major or natural minor scale on its tonic.
    var scale: ModalScale {
        ModalScale(home: PitchClass(tonic), mode: isMinor ? .aeolian : .ionian)
    }
}
