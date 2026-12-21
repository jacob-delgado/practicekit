import Analysis
import Audio
import AudioEngine
import Foundation
import Journal
import Library
import Metronome
import Observation
import Practice
import PracticeVocabulary
import SongTempo
import Tabs
import Theory
import Tuner

/// One open song: its player, its controls and what the views show.
@MainActor
@Observable
final class PlayerModel {
    /// The song, with its info as last saved: correcting its tempo here
    /// replaces it (PlayerModel+Tempo.swift), and the library read again
    /// after a correction in any window does too (PlayerView). The click
    /// follows its tempo straight away.
    var song: Song {
        didSet {
            regrid(from: oldValue)
            if song.facts.key != oldValue.facts.key { readKey() }
        }
    }
    /// Where the key heard in the song is kept, for everyone.
    @ObservationIgnored let journal: Journal
    /// The song's separated tracks: a song without them has no player.
    let stems: StemFiles
    /// Where a save beside the song that fails is said, with Try Again.
    @ObservationIgnored let problems: LibraryProblems
    /// The person practicing, whose takes the player records and lists:
    /// each take is only its own person's. Fixed for the player's life,
    /// as the window builds the detail anew for each person practicing
    /// (`.id(models.personal.id)` in MainWindow), which keeps it so. Nil
    /// while nobody practices, when there are none, and Record says why.
    @ObservationIgnored let practicing: LibraryProblems.Owner?
    /// The people now, by ID, read as the takes are: whether anyone else
    /// keeps takes of the song counts only them, never what's left of
    /// someone removed.
    @ObservationIgnored let people: @MainActor () -> Set<UUID>
    private(set) var phase = Phase.loading {
        didSet { songClick.use(player) }
    }
    private(set) var peaks: [Float] = []
    /// Each stem's shape, finely enough to zoom in 16 times.
    private(set) var stemPeaks: [Stem: [Float]] = [:]
    /// How far the waveform is zoomed in: 1 shows the whole song, up to 16.
    var zoom = 1.0
    /// Whether the waveform shows a lane for each stem.
    var showsStems = false
    /// The lyrics kept beside the song, if any.
    var lyrics: SongLyrics?
    /// Whether the lyrics show under the waveform (View › Show Lyrics).
    var showsLyrics = false
    /// Whether a lyrics file is being chosen to import (File › Import
    /// Lyrics File…).
    var isChoosingLyricsFile = false
    /// What looking lyrics up online said, while it says something.
    var lyricsProblem: String?
    /// Whether lyrics are being looked up now.
    var isLookingUpLyrics = false
    /// Whether the notes heard show under the waveform (View › Show Notes).
    var showsNotes = false {
        didSet { if showsNotes { findNotes() } }
    }
    /// The part whose notes show.
    var notesStem = Stem.other {
        didSet { findNotes() }
    }
    /// The notes found in each part so far.
    var noteRolls: [Stem: NoteRoll] = [:]
    /// The parts whose notes are being found now.
    var findingNotes: Set<Stem> = []
    /// Why a part's notes couldn't be found, by part.
    var noteProblems: [Stem: String] = [:]
    /// The song's chords in time.
    let chordLane: ChordLane
    /// The song's tab.
    let tabLane: TabLane
    private(set) var durationSeconds = 0.0
    private(set) var positionSeconds = 0.0 {
        // A jump while paused starts the click played on again there.
        didSet { songClick.songMoved() }
    }
    /// The loop pass playing now, from 1.
    private(set) var loopPass = 1
    /// Paused or playing, and what is recorded along with it: changed
    /// only by its own transitions, through ``changePlayback(_:)``.
    private(set) var playback = SongPlayback.paused(.off) {
        didSet {
            guard playback.isPlaying != oldValue.isPlaying else { return }
            wakeLock.hold(playback.isPlaying)
            if playback.isPlaying {
                playingStretch = (.now, playRecorder?())
            } else {
                reportPlaying()
            }
            if !playback.isPlaying {
                songClick.songPaused()
                onPaused?()
            }
        }
    }
    /// Whether the song is playing.
    var isPlaying: Bool { playback.isPlaying }
    /// Makes, as each stretch of playing starts, what records it once it
    /// ends: from when, for how many seconds. Made at the start, so the
    /// stretch is kept for whoever was practicing then.
    @ObservationIgnored var playRecorder: (() -> ((Date, Double) -> Void)?)?
    /// Told when playback runs off the end of the song.
    @ObservationIgnored var onFinished: (() -> Void)?
    /// What Play does instead, while a setlist waits to open its next song.
    @ObservationIgnored var playInstead: (() -> Void)?
    /// Told in the same call as the song starts playing on its found
    /// beats, or as they are found while it plays, before it is heard: a
    /// metronome beside it hands over then, never a turn later. Told only
    /// once Play or a run has started, so one that fails changes no click.
    @ObservationIgnored var onPlaysOnItsBeats: (() -> Void)?
    /// Told as the song stops playing, paused or at its end: a step's
    /// click held silent as it played comes back (``ClickHandOff/holdsTheMetronome``).
    @ObservationIgnored var onPaused: (() -> Void)?
    /// The stretch of playing in progress: since when, and what records it.
    @ObservationIgnored private var playingStretch:
        (since: Date, record: ((Date, Double) -> Void)?)?
    @ObservationIgnored private let wakeLock = WakeLock(reason: "Playing a song to practice with")
    /// Nothing, a marked start, or a loop (`LoopMarker`).
    /// Set through the loop functions in PlayerModel+Loop.swift.
    var loopMarker = LoopMarker.none
    /// The end ] last tried that didn't come after the loop's start, until
    /// the loop or its start changes.
    var loopEndRefusal: LoopMarker.EndNotAfterStart?
    /// The looped range, if looping.
    var loop: ClosedRange<Double>? { loopMarker.range }
    /// The song's player, once it is ready.
    var player: PracticePlayer? {
        if case .ready(let player) = phase { player } else { nil }
    }
    /// The song's key, guessed from its sound once the stems load.
    var keyGuess: KeyEstimate?
    /// The song's likely key, from its chords and sound, or as the person
    /// chose it; read once the sound is analyzed.
    var likelyKey: ModalScale?
    /// Whether the person chose ``likelyKey``.
    var isKeyChosen = false
    /// How the song was recorded: its tuning and the band's capo. A
    /// change while the song's tuning couldn't be read holds until the
    /// person leaves the song; the tuning read isn't saved back.
    var songTuning = SongTuning() {
        didSet {
            guard !isApplyingSavedSettings else { return }
            let (tuning, folder) = (songTuning, song.folder)
            reads.save(
                "tuning", ofSong: song.name, file: SongTuning.url(in: folder),
                ifUnread: .lastsUntilLeft
            ) {
                try tuning.save(to: folder)
            }
        }
    }
    /// The capo on the person's guitar; for this visit. While a session's
    /// step holds it with Key for a run that tests the song (``keptCapo``),
    /// the run's: a capo the person sets is theirs, and ends that hold.
    var yourCapo = 0 {
        didSet {
            guard yourCapo != oldValue, !isApplyingSavedSettings else { return }
            personMovedCapo()
        }
    }
    /// The tuning of the person's guitar: the song's once they retune to
    /// it, standard again once they shift the song instead; for this visit.
    var yourTuning = GuitarTuning.standard
    /// Whether the Tuning and Capo sheet is open.
    var isShowingTuning = false
    /// Whether the Song Tempo sheet is open.
    var isShowingTempo = false
    /// The tempo chosen in Song Tempo while it is open, for the click to
    /// play so it can be heard against the song; nil keeps the song's.
    var tempoTried: Int? { didSet { player?.clickGrid = clickGrid } }
    /// The changes to the song's tempo made here, which Edit › Undo and
    /// Redo act on; nil before the first.
    @ObservationIgnored var tempoEditor: TempoEditor?
    /// Whether the song's beats are still being sought, were found, so it
    /// can have a click, or weren't.
    var beatSearch = BeatSearch.underWay {
        didSet { if hasBeats, oldValue != .found, isPlaying { onPlaysOnItsBeats?() } }
    }
    /// The song's tempo as the metronome takes it when the beats weren't
    /// found, for this visit.
    @ObservationIgnored var metronomeTempo = TempoFromSong()
    /// The tempo of the beats found in the drums, which the click plays
    /// at, or a share of (``clickGrid``); nil until they are found.
    var foundBeatsBPM: Double? { didSet { beatsFound() } }
    /// The song as it was before its tempo changed while its beats were
    /// still to be found, so the click's bar follows the change once they
    /// are (``regrid(from:)``); nil otherwise.
    @ObservationIgnored var songAwaitingBeats: Song?
    /// What has played since a session last marked a run, for what the
    /// next run covered (PlayerModel+Sections.swift); nil until played.
    @ObservationIgnored var playedSinceRun: PlayedSinceLastRun?
    /// How hard each beat found is struck, for which of them a thinned
    /// click starts from; set before ``foundBeatsBPM``.
    var beatStrengths: [Double] = []
    /// When each beat found falls, in seconds, for the notes' beat and bar
    /// lines; empty until found.
    var beatTimes: [Double] = []
    /// The person practicing's takes of this song, oldest first.
    var takes: [TakeFiles.Kept] = []
    /// The takes whose sound couldn't be read, to delete.
    var unreadableTakes: [TakeFiles.Listed] = []
    /// Whether anyone else among the people keeps takes of the song,
    /// which show only to them.
    var othersRecorded = false
    /// Why recording could not start, to say so.
    var recordingProblem: InputProblem?
    /// Why a take couldn't be saved, muted or deleted, to say so.
    var takeProblem: String?
    /// Counts the takes' loads, so only the latest one asked for lands.
    @ObservationIgnored var takesLoad = 0
    /// The click on the song's own beats: on or off, how loud, held
    /// silent for another click, and played on while the song is paused.
    @ObservationIgnored private(set) lazy var songClick = SongClickModel(
        isSongPlaying: { [weak self] in self?.isPlaying == true },
        settingChanged: { [weak self] in self?.saveSettings() })
    /// The whole song's volume against the guitar, kept from song to song.
    var songVolume: Float = PlayerModel.savedSongVolume {
        didSet {
            player?.volume = songVolume
            AppSettings.store.set(songVolume, forKey: AppSettings.songVolume)
        }
    }

    private static var savedSongVolume: Float {
        AppSettings.store.object(forKey: AppSettings.songVolume) as? Float ?? 1
    }

    /// The click's bar: its beats, so the click accents the first, and
    /// which click the accent falls on.
    var bar = ClickBar() {
        didSet {
            // Following a change of song calls the bar's mutating method
            // whether or not it changes; only a change is saved.
            guard bar != oldValue else { return }
            player?.beatsPerBar = bar.beats
            player?.accentOffset = bar.accentOffset
            saveSettings()
        }
    }

    /// 1 is as recorded.
    var speed = 1.0 {
        didSet {
            player?.speed = speed
            songClick.followSpeed(from: oldValue)
            applyLoopRest()  // the rest is in seconds of real time
            saveSettings()
        }
    }

    /// The Key heard, in semitones; tuning correction is added on top. The
    /// person's, saved, or the band's key while a session's step holds it
    /// for a run that tests the song (``keptKey``): a Key the person sets
    /// is theirs, and ends the hold.
    var keyShift = KeyShift.none {
        didSet {
            applyPitch()
            guard !isApplyingSavedSettings else { return }
            personMovedKey()
            saveSettings()
        }
    }
    /// The person's own Key while a session's step holds Key at the band's
    /// key for a run that tests the song, saved in place of the Key heard
    /// (PlayerModel+TestSetUp.swift); nil while Key is theirs.
    var keptKey: KeyShift?
    /// The person's own capo while a session's step holds it with Key for
    /// a run that tests the song, given back after it; nil while the capo
    /// is theirs.
    var keptCapo: Int?
    /// What a session step's set-up moved of Key and the capo, as it was
    /// made, until the person moves them; nil when it moved neither.
    var keyMoveForTheTest: KeyMove?
    /// Told what the player holds of a session step's set-up after the
    /// person changes a control that ends part of it.
    @ObservationIgnored var testSetUpChanged: ((TestSetUp) -> Void)?

    /// Whether a recording that is off the tuner's pitch of A is pulled to
    /// it.
    var correctsTuning = true {
        didSet {
            applyPitch()
            saveSettings()
        }
    }

    /// The stems' fader strips, as saved; the person changes them through
    /// ``changeStrip(_:to:)``.
    var mix = MixSettings() {
        didSet {
            player?.mix = heardMix
            saveSettings()
        }
    }
    /// The guitar part off over the mix for playing along, alone or with
    /// the rest of the band brought back, this time only: the song's saved
    /// mix is unchanged (``RunMix``).
    var runMix = RunMix.saved {
        didSet { player?.mix = heardMix }
    }
    /// The register heard on its own, this time only; nil is the whole song.
    var focus: FocusBand? {
        didSet { player?.focus = focus }
    }
    /// Whether the Save Loop as Section sheet is open.
    var isNamingLoop = false
    /// The song's named parts, kept beside it.
    private(set) var sections = SongSections()
    @ObservationIgnored var pendingSave: Task<Void, Never>?
    /// Whether the setup saved beside the song is being applied: not a
    /// change to save back, least of all by a model SwiftUI makes and drops.
    @ObservationIgnored var isApplyingSavedSettings = false
    /// The setup as last kept beside the song, read or saved: a save that
    /// fails names what changed since.
    @ObservationIgnored var keptSettings = SongSettings()
    /// The saved speed while a setlist plays the song at full speed, saved
    /// in its place: a speed changed during the run is for the run.
    @ObservationIgnored var keptSpeed: Double?
    @ObservationIgnored private var lastOfflineRender: Date?
    /// The song's files this player read, and those it couldn't, which
    /// it never saves over; said once it shows.
    let reads: SongFileReads

    /// The player for `song`, set up as the person last left it (#29),
    /// recording and listing the takes of `practicing`, the person
    /// practicing, among `people`, the people now.
    init(
        song: Song, stems: StemFiles, journal: Journal, problems: LibraryProblems,
        practicing: LibraryProblems.Owner?, people: @escaping @MainActor () -> Set<UUID>
    ) {
        self.song = song
        self.stems = stems
        self.journal = journal
        self.problems = problems
        self.practicing = practicing
        self.people = people
        let reads = SongFileReads(problems: problems)
        self.reads = reads
        chordLane = ChordLane(folder: song.folder, name: song.name, reads: reads)
        tabLane = TabLane(folder: song.folder, name: song.name, reads: reads)
        readFiles()
    }

    /// Reads the song's own files. The model is made in its view's init,
    /// which SwiftUI reruns on every redraw, so what couldn't be read is
    /// said only once the player shows.
    private func readFiles() {
        let (name, folder) = (song.name, song.folder)
        reads.read("\(name)'s sections", file: SongSections.url(in: folder)) { [weak self] in
            self?.sections = try SongSections.load(from: folder)
        }
        readLyrics()
        reads.read("\(name)'s chords", file: ChordTimeline.url(in: folder)) { [weak self] in
            try self?.chordLane.read()
        }
        reads.read("\(name)'s tab", file: SongTab.url(in: folder)) { [weak self] in
            try self?.tabLane.read()
        }
        let settings = SongSettings.url(in: folder)
        reads.read("\(name)'s \(SongSettings.whatItKeeps)", file: settings) { [weak self] in
            try self?.applySavedSettings()
        }
    }

    /// How many times the person asked to load the song again; the view
    /// loads it each time this changes.
    private(set) var attempts = 0

    /// Loads a song that couldn't load once more, showing it loading.
    func tryAgain() {
        guard case .failed = phase else { return }
        phase = .loading
        attempts += 1
    }

    /// Stop after the loop plays this many times; nil loops forever.
    var stopAfterPasses: Int? {
        didSet { player?.stopAfterPasses = stopAfterPasses }
    }
}

/// Loading the song, and Play, the speed, the section and the pitch as
/// the controls change them.
extension PlayerModel {
    /// Decodes the stems (off the main actor) and starts the player, when
    /// loading: one already loaded, or failed until Try Again, stays as
    /// it is.
    func load() async {
        guard phase == .loading else { return }
        loadTuning()
        reads.sayUnread()
        playSettingsWaiting()
        let stems = stems
        let decoded: Decoded
        do {
            decoded = try await Task.detached(priority: .userInitiated) {
                try Self.decode(stems)
            }.value
        } catch {
            phase = .failed(.tracksUnreadable)
            return
        }
        do {
            let player = try Self.makePlayer(decoded.stems)
            player.mix = heardMix
            player.speed = speed
            player.volume = songVolume
            player.beatsPerBar = bar.beats
            player.accentOffset = bar.accentOffset
            player.focus = focus
            peaks = decoded.peaks
            stemPeaks = decoded.stemPeaks
            durationSeconds = decoded.durationSeconds
            phase = .ready(player)
            applyPitch()
            await suggestSections(from: decoded.stems)
            loadTakes()
            await analyze(decoded.stems, into: player)
        } catch PracticeRenderer.Failure.stemsDoNotMatch {
            // Each track read, but they differ in length or rate.
            phase = .failed(.tracksUnreadable)
        } catch {
            phase = .failed(.soundUnavailable)
        }
    }

    /// Play or Pause, unless something plays instead (``playInstead``).
    func togglePlay() {
        if let playInstead {
            playInstead()
            return
        }
        if isPlaying { pause() } else { play() }
    }

    func changeSpeed(by step: Double) {
        let range = SongSettings.speedRange
        speed = min(max(speed + step, range.lowerBound), range.upperBound)
    }

    /// The section playing now, if any: inside a part's loop, the part
    /// (``loop(_:)``), so the strip, its row and Loop Section name the
    /// part practiced, not one its lead-in or landing bar passes through.
    var currentSection: SongSection? {
        loopMarker.section(playingAt: positionSeconds, in: sections)
    }

    /// The Key shift, and with Match Your Tuner on, the recording pulled
    /// to the pitch of A this Mac's tuner tunes to (A = 440 Hz unless
    /// changed in Settings › Advanced), the person's own guitar's, where
    /// export retunes mixes to A = 440 Hz for other players: again when
    /// that changes. A recording not yet measured isn't moved, as the
    /// mixer says.
    func applyPitch() {
        let tuner = Semitones(AppSettings.tuningPitchOfA.semitonesFromStandard)
        let measured = song.tuningOffset.map {
            RecordingPitch(offset: $0).correction(toTunerAt: tuner).value
        }
        let correction = correctsTuning ? measured ?? 0 : 0
        player?.transpose = Semitones(Double(keyShift.semitones) + correction)
    }
}

/// Moving to a place, and playing from one, counted in.
extension PlayerModel {
    /// Moves the song to `seconds`, as the person asks: a take being
    /// recorded ends there.
    func seek(toSeconds seconds: Double) {
        endTakeAtSeek()
        seekForPlay(toSeconds: seconds)
    }

    /// Moves the song to `seconds` for Play or Record itself: a take they
    /// begin records on from there.
    func seekForPlay(toSeconds seconds: Double) {
        let clamped = min(max(0, seconds), durationSeconds)
        player?.seek(toSeconds: clamped)
        positionSeconds = clamped
    }

    /// Plays `player` from `seconds` into the song after `countIn`'s
    /// clicks, or at once without one; the transition that plays it is
    /// the caller's.
    func play(
        fromSeconds seconds: Double, countingIn countIn: CountIn?, on player: PracticePlayer
    ) {
        let clamped = min(max(0, seconds), durationSeconds)
        // The jump, any count-in and Play in one change of the controls.
        player.play(fromSeconds: clamped, countingIn: countIn)
        if countIn == nil { songClick.songPlays() } else { songClick.songCountedIn() }
        positionSeconds = clamped
    }

    /// Plays `player` from `start`, where Play's transition said, a bar
    /// early into the loop with the lead-in on.
    func startPlaying(_ player: PracticePlayer, from start: SongPlayback.Start) {
        let asked: Double? =
            switch start {
            case .whereItIs: nil
            case .songStart: 0
            case .loopStart: loop?.lowerBound
            }
        startPlaying(player, fromSeconds: asked)
    }

    /// Plays `player` from `asked` seconds into the song, or from where
    /// it is with none, a bar early into the loop with the lead-in on. A
    /// jump and Play are one change of the player's controls, which also
    /// hands a click played on while paused to the song's own.
    private func startPlaying(_ player: PracticePlayer, fromSeconds asked: Double?) {
        // Before the hand-off hears of Play, which may let a hold go.
        songClick.playPressed()
        playsOnItsBeats()
        if let seconds = leadIntoLoop(from: asked ?? positionSeconds) ?? asked {
            let clamped = min(max(0, seconds), durationSeconds)
            player.play(fromSeconds: clamped)
            positionSeconds = clamped
        } else {
            player.play()
        }
        songClick.songPlays()
    }
}

/// Changing what the player is doing, only by the playback's transitions.
extension PlayerModel {
    typealias Refusal = SongPlayback.Refusal

    /// Changes ``playback`` by `transition`, one of its own, returning what
    /// it says to do; one its mode refuses throws, leaving it as it was,
    /// and one every mode takes, as the player reports the loop or the
    /// song moved, throws nothing (`Never`). Only a change is set: the
    /// loop is followed many times a second.
    func changePlayback<Outcome, Failure: Error>(
        _ transition: (inout SongPlayback) throws(Failure) -> Outcome
    ) throws(Failure) -> Outcome {
        var next = playback
        let outcome = try transition(&next)
        if next != playback { playback = next }
        return outcome
    }

    /// What a change of the playback its mode doesn't take needs: nothing
    /// where it can be asked so, as Pause of a song paused already, a run
    /// marked with no take of it, or the microphone answering for a run no
    /// longer arming. The callers rule out the rest, so one is a mistake.
    static func nothingToDo(_ refusal: Refusal) {
        switch refusal {
        case .alreadyPaused, .notTheRun, .notArming: break
        case .alreadyPlaying, .runArmed, .recording, .runNotArmed, .notRecording:
            Mistake.report("The song's playback refused what its caller ruled out: \(refusal)")
        }
    }
}

/// The song's sections: suggested as it loads, and changed and saved
/// beside it.
extension PlayerModel {
    /// A song that has never had sections gets suggested ones, unconfirmed
    /// ("Chorus?", dashed) until the person confirms or edits them, saved
    /// as the song opening works them out
    /// (``SongFileReads/tidy(_:ofSong:file:_:)``): never over the
    /// person's, saved before or meanwhile, nor over sections that couldn't
    /// be read, and Quit never asks about them. A song whose sections were
    /// all removed keeps none.
    private func suggestSections(from stems: [Stem: AudioSamples]) async {
        let file = SongSections.url(in: song.folder)
        guard reads.mayTidy(file) else { return }
        let suggestions = await Task.detached(priority: .utility) {
            SectionFinder.suggest(
                harmony: [stems[.bass], stems[.other]].compactMap { $0 },
                layers: Stem.allCases.compactMap { stems[$0] })
        }.value
        // Asked again: Try Again, or another window, may have saved the
        // person's sections while the song was heard.
        guard !suggestions.isEmpty, sections.all.isEmpty, reads.mayTidy(file) else { return }
        for suggestion in suggestions {
            sections.add(
                SongSection(
                    name: suggestion.name, start: suggestion.start, end: suggestion.end,
                    isConfirmed: false))
        }
        let (sections, folder) = (sections, song.folder)
        reads.tidy("sections", ofSong: song.name, file: file) { try sections.save(to: folder) }
    }

    /// Changes the sections and saves them beside the song; not while
    /// they couldn't be read, as saving would erase them.
    func changeSections(_ change: (inout SongSections) -> Void) {
        guard reads.allowsChange(to: SongSections.url(in: song.folder), .isNotMade) else { return }
        change(&sections)
        saveSections()
    }

    /// Keeps the sections beside the song.
    private func saveSections() {
        let (sections, folder) = (sections, song.folder)
        reads.save("sections", ofSong: song.name, file: SongSections.url(in: folder)) {
            try sections.save(to: folder)
        }
    }
}

/// Playing and pausing, and following playback as it goes.
extension PlayerModel {
    /// Plays the song from where it is, if paused, whatever Play does
    /// instead: an armed take starts its run, a song played to its end
    /// starts again, and a loop played its times plays the loop again.
    func play() {
        play(orFromSeconds: nil)
    }

    /// Plays the song from `seconds` into it, if paused, the jump and Play
    /// one change of the player's controls, as a setlist starts a song
    /// again; an armed take starts its run instead, as at Play.
    func play(fromSeconds seconds: Double) {
        play(orFromSeconds: seconds)
    }

    private func play(orFromSeconds seconds: Double?) {
        guard let player else { return }
        let outcome: SongPlayback.PlayOutcome
        do {
            outcome = try changePlayback { playback throws(Refusal) in
                try playback.play(after: player.halt)
            }
        } catch {
            return Self.nothingToDo(error)
        }
        switch outcome {
        case .play(let start):
            if let seconds {
                startPlaying(player, fromSeconds: seconds)
            } else {
                startPlaying(player, from: start)
            }
        // As Record does, which alone starts the run.
        case .startTheRun: toggleRecording()
        }
    }

    /// Pauses, if playing: a take being recorded ends there and is kept.
    /// The run's, paused in its count-in, isn't made and waits armed again.
    func pause() {
        let countingIn = player?.isCountingIn == true
        let ending: SongPlayback.TakeEnding
        do {
            ending = try changePlayback { playback throws(Refusal) in
                try countingIn ? playback.pauseCountingIn() : playback.pause()
            }
        } catch {
            return Self.nothingToDo(error)
        }
        player?.pause()
        guard let player else { return }
        switch ending {
        case .noTake: break
        case .takeEnds: keepTake(from: player)
        // None of the song was heard to keep.
        case .takeUnmade: _ = player.stopRecording()
        }
    }

    /// The song starts playing on its found beats: a metronome beside it
    /// hands over (``onPlaysOnItsBeats``).
    func playsOnItsBeats() {
        if hasBeats { onPlaysOnItsBeats?() }
    }

    /// Reports the stretch of playing in progress, if any; the player is
    /// closing or paused.
    func reportPlaying() {
        guard let stretch = playingStretch else { return }
        playingStretch = nil
        stretch.record?(stretch.since, Date.now.timeIntervalSince(stretch.since))
    }

    /// Whether the playhead moves between the position's updates: while
    /// playing on speakers. Offline (under UI test) the position moves only
    /// as audio is rendered, so there is nothing to draw in between.
    var animatesPlayhead: Bool { isPlaying && Self.output == .speakers }

    /// The play position as heard at this moment, read from the player each
    /// time: for drawing the playhead on every display frame.
    /// ``positionSeconds`` follows it less often, for everything else.
    func livePositionSeconds() -> Double {
        guard isPlaying, let player else { return positionSeconds }
        return Double(player.position) / player.sampleRate
    }

    /// Reads the play position from the audio thread; the view calls it
    /// about thirty times a second while playing.
    func refreshPosition() {
        guard let player else { return }
        advanceOfflinePlayback(player)
        let position = Double(player.position) / player.sampleRate
        notePlayed(from: positionSeconds, to: position)
        positionSeconds = position
        if !player.isClickPlayedOnHeard { songClick.clickHandedOver() }
        loopPass = player.completedLoopPasses + 1
        followTake(on: player)
        // Stopped by itself, at the song's end or after the loop's times:
        // paused there, and a setlist hears of the end.
        guard isPlaying, let halt = player.halt else { return }
        pause()
        if halt == .endOfSong { onFinished?() }
    }

    /// Under UI test the player renders offline, with no sound device to pull
    /// audio through it; while playing, render as much as has elapsed so the
    /// position moves as it would on speakers.
    private func advanceOfflinePlayback(_ player: PracticePlayer) {
        guard Self.output == .offline else { return }
        // Time spent paused is not played: the clock starts again on resume.
        guard isPlaying else {
            lastOfflineRender = nil
            return
        }
        let now = Date.now
        defer { lastOfflineRender = now }
        guard let last = lastOfflineRender else { return }
        let frames = Int(now.timeIntervalSince(last) * player.sampleRate)
        guard frames > 0 else { return }
        do {
            _ = try player.renderOffline(frames: frames)
        } catch {
            // Rendering offline cannot fail in a way the test should not
            // see; a failure simply leaves the position where it was.
        }
    }
}

extension PlayerModel {
    /// The player as it is once `song`'s stems have loaded, drawn from each
    /// stem's `stemPeaks` rather than decoded audio, its player silence
    /// rendered nowhere: no sound device. For previews. Like any
    /// player it looks beside `song` for its sections, lyrics, chords, tab
    /// and mix as it is made; a sample song's folder has none
    /// (``PreviewLibrary/folder``). Its takes are `practicing`'s, nobody's
    /// with nil, and nobody else is among the people.
    static func loaded(
        _ song: Song, problems: LibraryProblems, stemPeaks: [Stem: [Float]],
        durationSeconds: Double, sections: [SongSection] = [],
        playback: SongPlayback = .paused(.off),
        practicing: LibraryProblems.Owner? = PreviewLibrary.practicing
    ) -> PlayerModel {
        let model = PlayerModel(
            song: song, stems: PreviewLibrary.stems(in: song.folder),
            journal: PreviewLibrary.inMemoryJournal(), problems: problems,
            practicing: practicing, people: { Set(practicing.map { [$0.id] } ?? []) })
        model.stemPeaks = stemPeaks
        model.peaks =
            WaveformPeaks(combining: Stem.allCases.compactMap { stemPeaks[$0] }, into: 800).values
        model.durationSeconds = durationSeconds
        model.sections = SongSections(sections)
        model.playback = playback
        do {
            model.phase = .ready(try silentPlayer(lasting: durationSeconds))
        } catch {
            // A preview whose player couldn't be made shows the song
            // couldn't load, rather than passing for one that did.
            model.phase = .failed(.soundUnavailable)
        }
        return model
    }

    /// `seconds` of silence in each stem, rendered only when asked: a
    /// player that needs no sound device, so a preview's seek lands in the
    /// song. For previews, at a rate low enough to cost little memory.
    private static func silentPlayer(lasting seconds: Double) throws -> PracticePlayer {
        let rate = 1_000.0
        let silence = [Float](repeating: 0, count: max(1, Int(seconds * rate)))
        let stems = Dictionary(
            uniqueKeysWithValues: Stem.allCases.map {
                ($0, AudioSamples(channels: [silence, silence], sampleRate: rate))
            })
        return try PracticePlayer(stems: stems, output: .offline)
    }

    /// A player for `song` that couldn't load, for `failure`. For previews.
    static func failed(_ song: Song, _ failure: LoadFailure) -> PlayerModel {
        let model = PlayerModel(
            song: song, stems: PreviewLibrary.stems(in: song.folder),
            journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(),
            practicing: PreviewLibrary.practicing, people: { [] })
        model.phase = .failed(failure)
        return model
    }
}
