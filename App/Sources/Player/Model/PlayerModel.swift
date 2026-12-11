import Analysis
import Audio
import AudioEngine
import Foundation
import Library
import Metronome
import Observation
import Practice
import SongTempo
import Tabs
import Theory
import Tuner

/// One open song: its player, its controls and what the views show.
@MainActor
@Observable
final class PlayerModel {
    /// Loading the song's stems, ready with the player they make, or
    /// unable to load and why. One value, so there is a player exactly
    /// while the song is ready.
    enum Phase: Equatable {
        case loading
        case ready(PracticePlayer)
        case failed(LoadFailure)

        /// Whether the song has loaded, its player ready.
        var isReady: Bool {
            if case .ready = self { true } else { false }
        }

        static func == (lhs: Phase, rhs: Phase) -> Bool {
            switch (lhs, rhs) {
            case (.loading, .loading): true
            case (.ready(let left), .ready(let right)): left === right
            case (.failed(let left), .failed(let right)): left == right
            case (.loading, _), (.ready, _), (.failed, _): false
            }
        }
    }

    /// The song, with its info as last saved: correcting its tempo here
    /// replaces it (PlayerModel+Tempo.swift), and the library read again
    /// after a correction in any window does too (PlayerView). The click
    /// follows its tempo straight away.
    var song: Song { didSet { regrid(from: oldValue) } }
    /// The song's separated tracks: a song without them has no player.
    let stems: StemFiles
    /// Where a save beside the song that fails is said, with Try Again.
    @ObservationIgnored let problems: LibraryProblems
    private(set) var phase = Phase.loading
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
    private(set) var positionSeconds = 0.0
    /// The loop pass playing now, from 1.
    private(set) var loopPass = 1
    /// Paused or playing, and what is recorded along with it: changed
    /// only by its own transitions, through ``changePlayback(_:)`` and
    /// ``notePlayback(_:)``.
    private(set) var playback = SongPlayback.paused(.off) {
        didSet {
            guard playback.isPlaying != oldValue.isPlaying else { return }
            wakeLock.hold(playback.isPlaying)
            if playback.isPlaying {
                playingStretch = (.now, playRecorder?())
            } else {
                reportPlaying()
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
    /// person leaves the song.
    var songTuning = SongTuning() {
        didSet {
            let (tuning, folder) = (songTuning, song.folder)
            reads.save(
                "\(song.name)'s tuning", file: SongTuning.url(in: folder),
                ifUnread: .lastsUntilLeft
            ) {
                try tuning.save(to: folder)
            }
        }
    }
    /// The capo on the person's guitar; for this visit.
    var yourCapo = 0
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
    var beatSearch = BeatSearch.underWay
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
    /// The takes recorded along with this song, oldest first.
    var takes: [TakeFiles.Kept] = []
    /// The takes whose sound couldn't be read, to delete.
    var unreadableTakes: [TakeFiles.Listed] = []
    /// What is recorded along with the song now.
    var recording: RecordingAlong { playback.recording }
    /// Why recording could not start, to say so.
    var recordingProblem: InputProblem?
    /// Why a take couldn't be saved, muted or deleted, to say so.
    var takeProblem: String?
    /// Counts the takes' loads, so only the latest one asked for lands.
    @ObservationIgnored var takesLoad = 0
    /// The click on the song's own beats, on or off, and how loud.
    var songClick = SongClickSetting() {
        didSet {
            if !songClick.isOn { playsClickWhilePaused = false }
            player?.clickVolume = heardClickVolume
            saveSettings()
        }
    }
    /// Whether the song's own click plays on while it is paused, from
    /// where it stands (``ClickHandOff/PausedClick/playsOn``): Play hands
    /// it to the song's own.
    private(set) var playsClickWhilePaused = false {
        didSet { player?.previewsClick = playsClickWhilePaused }
    }
    /// Whether the song's own click is held silent, as set and unsaved,
    /// while the metronome is the click (``ClickHandOff/holdsTheSongsOwnClick``).
    var isClickHeld = false {
        didSet { player?.clickVolume = heardClickVolume }
    }
    /// The whole song's volume against the guitar, kept from song to song.
    var songVolume: Float = PlayerModel.savedSongVolume {
        didSet {
            player?.volume = songVolume
            UserDefaults.standard.set(songVolume, forKey: AppSettings.songVolume)
        }
    }

    private static var savedSongVolume: Float {
        UserDefaults.standard.object(forKey: AppSettings.songVolume) as? Float ?? 1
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
            applyLoopRest()  // the rest is in seconds of real time
            saveSettings()
        }
    }

    /// The user's key change in semitones; tuning correction is added on top.
    var keyShift = KeyShift.none {
        didSet {
            applyPitch()
            saveSettings()
        }
    }

    /// Whether a recording that is off A440 is pulled back to it.
    var correctsTuning = true {
        didSet {
            applyPitch()
            saveSettings()
        }
    }

    /// The stems' fader strips.
    var mix = MixSettings() {
        didSet {
            guitarIsOff = false
            player?.mix = mix
            saveSettings()
        }
    }
    /// Whether the guitar part is muted for playing along, this time only:
    /// the song's saved mix is unchanged, and any mixer change brings it back.
    var guitarIsOff = false
    /// Where Key was before the song was set up for a run that tests it,
    /// in the song's own key; nil when it was there already.
    var keyBeforeTheTest: KeyShift?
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
    /// The saved speed while a setlist plays the song at full speed, saved
    /// in its place: a speed changed during the run is for the run.
    @ObservationIgnored var keptSpeed: Double?
    @ObservationIgnored private var lastOfflineRender: Date?
    /// The song's files this player read, and those it couldn't, which
    /// it never saves over; said once it shows.
    let reads: SongFileReads

    /// The player for `song`, set up as the person last left it (#29).
    init(song: Song, stems: StemFiles, problems: LibraryProblems) {
        self.song = song
        self.stems = stems
        self.problems = problems
        let reads = SongFileReads(problems: problems)
        self.reads = reads
        chordLane = ChordLane(folder: song.folder, reads: reads)
        tabLane = TabLane(folder: song.folder, reads: reads)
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
        reads.read("\(name)'s lyrics", file: SongLyrics.url(in: folder)) { [weak self] in
            self?.lyrics = try SongLyrics.load(from: folder)
        }
        reads.read("\(name)'s chords", file: ChordTimeline.url(in: folder)) { [weak self] in
            try self?.chordLane.read()
        }
        reads.read("\(name)'s tab", file: SongTab.url(in: folder)) { [weak self] in
            try self?.tabLane.read()
        }
        let settings = SongSettings.url(in: folder)
        reads.read("\(name)'s mix and speed", file: settings) { [weak self] in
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

    /// Decodes the stems (off the main actor) and starts the player, when
    /// loading: one already loaded, or failed until Try Again, stays as
    /// it is.
    func load() async {
        guard phase == .loading else { return }
        loadTuning()
        reads.sayUnread()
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
            player.clickVolume = heardClickVolume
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

    /// The section playing now, if any.
    var currentSection: SongSection? { sections.section(at: positionSeconds) }

    /// Stop after the loop plays this many times; nil loops forever.
    var stopAfterPasses: Int? {
        didSet { player?.stopAfterPasses = stopAfterPasses }
    }

    /// The Key shift, and with Match Your Tuner on, the recording pulled
    /// to the pitch of A the tuner tunes to (A440 unless changed): again
    /// when that changes. A recording not yet measured isn't moved, as
    /// the mixer says.
    func applyPitch() {
        let tuner = AppSettings.tuningPitchOfA.semitonesFromStandard
        let measured = song.info.tuningOffset.map { tuner - $0.value } ?? 0
        let correction = correctsTuning ? measured : 0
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
        if let countIn {
            player.play(fromSeconds: clamped, countingIn: countIn)
        } else {
            player.seek(toSeconds: clamped)
            player.play()
        }
        playsClickWhilePaused = false
        positionSeconds = clamped
    }

    /// Plays `player` from `start`, where Play's transition said, a bar
    /// early into the loop with the lead-in on.
    func startPlaying(_ player: PracticePlayer, from start: SongPlayback.Start) {
        switch start {
        case .whereItIs: break
        case .songStart: seekForPlay(toSeconds: 0)
        case .loopStart: if let loop { seekForPlay(toSeconds: loop.lowerBound) }
        }
        leadIntoLoop()
        // Hands a click played on while paused to the song's own, in the
        // same change of the player's controls.
        player.play()
        playsClickWhilePaused = false
    }
}

/// Changing what the player is doing, only by the playback's transitions.
extension PlayerModel {
    typealias Refusal = SongPlayback.Refusal

    /// Changes ``playback`` by `transition`, one of its own, returning what
    /// it says to do; one its mode refuses throws, leaving it as it was.
    func changePlayback<Outcome>(
        _ transition: (inout SongPlayback) throws(Refusal) -> Outcome
    ) throws(Refusal) -> Outcome {
        var next = playback
        let outcome = try transition(&next)
        if next != playback { playback = next }
        return outcome
    }

    /// Changes ``playback`` by `transition`, one of its own that every mode
    /// takes, as the player reports the loop or the song moved. Only a
    /// change is set: the loop is followed many times a second.
    func notePlayback<Outcome>(_ transition: (inout SongPlayback) -> Outcome) -> Outcome {
        var next = playback
        let outcome = transition(&next)
        if next != playback { playback = next }
        return outcome
    }

    /// What a change of the playback its mode doesn't take needs: nothing,
    /// as Pause while paused, or the microphone answering for a run no
    /// longer being armed.
    static func nothingToDo(_ refusal: Refusal) {
        switch refusal {
        case .playing, .paused, .runArmed, .recording, .notRecording, .runNotArmed, .notArming,
            .notTheRun:
            break
        }
    }

    /// Shows `playback` with no sound following it. For previews.
    func preview(_ playback: SongPlayback) {
        self.playback = playback
    }
}

/// Reading the stems: their sound for the player, and the shapes the
/// waveform draws.
extension PlayerModel {
    private struct Decoded: Sendable {
        let stems: [Stem: AudioSamples]
        let peaks: [Float]
        let stemPeaks: [Stem: [Float]]
        let durationSeconds: Double
    }

    nonisolated private static func decode(_ files: StemFiles) throws -> Decoded {
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases { stems[stem] = try AudioFile.load(files.url(for: stem)) }
        var stemPeaks: [Stem: [Float]] = [:]
        for (stem, samples) in stems {
            stemPeaks[stem] = WaveformPeaks(of: samples, buckets: peakBuckets).values
        }
        // The whole song's shape from the stems' finer peaks: reading every
        // sample again would only find the same largest ones.
        let peaks = WaveformPeaks(
            combining: Stem.allCases.compactMap { stemPeaks[$0] }, into: 800)
        let drums = stems[.drums]
        return Decoded(
            stems: stems, peaks: peaks.values, stemPeaks: stemPeaks,
            durationSeconds: Double(drums?.frameCount ?? 0) / (drums?.sampleRate ?? 44_100))
    }
}

/// The song's sections: suggested, saved from a loop, renamed, and jumped between.
extension PlayerModel {
    /// A song that has never had sections gets suggested ones, unconfirmed
    /// ("Chorus?", dashed) until the person confirms or edits them. A song
    /// whose sections were all removed keeps none.
    private func suggestSections(from stems: [Stem: AudioSamples]) async {
        let file = SongSections.url(in: song.folder)
        guard !FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else {
            return
        }
        let suggestions = await Task.detached(priority: .utility) {
            SectionFinder.suggest(
                harmony: [stems[.bass], stems[.other]].compactMap { $0 },
                layers: Stem.allCases.compactMap { stems[$0] })
        }.value
        // Not over sections that couldn't be read: none are shown, but the
        // file holds them.
        guard !suggestions.isEmpty, sections.all.isEmpty, !reads.isUnread(file) else { return }
        for suggestion in suggestions {
            sections.add(
                SongSection(
                    name: suggestion.name, start: suggestion.start, end: suggestion.end,
                    isConfirmed: false))
        }
        saveSections()
    }

    /// Jumps to the next section after the play position, or the previous
    /// one (the start of the one playing when it has played a moment).
    func jumpToSection(forward: Bool) {
        let now = positionSeconds
        let target =
            forward
            ? sections.all.first { $0.start > now + 0.01 }
            : sections.all.last { $0.start < now - 1 }
        if let target { jump(to: target) }
    }

    /// Saves the loop as a section called `name`.
    func saveLoop(as name: String) {
        guard let loop else { return }
        changeSections {
            $0.add(SongSection(name: name, start: loop.lowerBound, end: loop.upperBound))
        }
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
        reads.save("\(song.name)'s sections", file: SongSections.url(in: folder)) {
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
        guard let player else { return }
        let start: SongPlayback.Start
        do {
            start = try changePlayback { playback throws(Refusal) in
                try playback.play(after: player.halt)
            }
        } catch .runArmed {
            return startTheRun()
        } catch {
            return Self.nothingToDo(error)
        }
        startPlaying(player, from: start)
    }

    /// Pauses, if playing: a take being recorded ends there and is kept.
    func pause() {
        let endsTake: Bool
        do {
            endsTake = try changePlayback { playback throws(Refusal) in try playback.pause() }
        } catch {
            return Self.nothingToDo(error)
        }
        player?.pause()
        if endsTake, let player { keepTake(from: player) }
    }

    /// Plays the song's own click on while it is paused, from where it
    /// stands, in the song's own callback; its click must be on.
    func playClickWhilePaused() {
        guard songClick.isOn, !isPlaying else { return }
        playsClickWhilePaused = true
    }

    /// Stops playing the click on while paused; it stays on for Play.
    func stopClickWhilePaused() {
        playsClickWhilePaused = false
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
    /// (``PreviewLibrary/folder``).
    static func loaded(
        _ song: Song, problems: LibraryProblems, stemPeaks: [Stem: [Float]],
        durationSeconds: Double, sections: [SongSection] = []
    ) -> PlayerModel {
        let model = PlayerModel(
            song: song, stems: PreviewLibrary.stems(in: song.folder), problems: problems)
        model.stemPeaks = stemPeaks
        model.peaks =
            WaveformPeaks(combining: Stem.allCases.compactMap { stemPeaks[$0] }, into: 800).values
        model.durationSeconds = durationSeconds
        model.sections = SongSections(sections)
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
            song: song, stems: PreviewLibrary.stems(in: song.folder), problems: LibraryProblems())
        model.phase = .failed(failure)
        return model
    }
}

extension PlayerModel {
    /// Why a song couldn't load.
    enum LoadFailure: Equatable {
        /// Its separated tracks are there but couldn't be read.
        case tracksUnreadable
        /// Its tracks were read, but the sound output wouldn't start.
        case soundUnavailable

        /// What happened and what to do, in a sentence or two.
        var message: String {
            switch self {
            case .tracksUnreadable:
                "This song's separated tracks couldn't be read. Check that your library's drive is "
                    + "connected and try again, or import the song again."
            case .soundUnavailable:
                "This song couldn't reach your speakers or headphones. Check Sound settings, "
                    + "then try again."
            }
        }
    }
}

extension PlayerModel {
    /// The player for `stems`, on `output`.
    private static func makePlayer(_ stems: [Stem: AudioSamples]) throws -> PracticePlayer {
        #if DEBUG
            if UITestLibrary.soundUnavailable { throw NoSoundOutput() }
        #endif
        return try PracticePlayer(stems: stems, output: output)
    }

    #if DEBUG
        /// A UI test's stand-in for a sound output that won't start.
        private struct NoSoundOutput: Error {}
    #endif

    /// Speakers, except under UI test, where the player renders offline so
    /// tests never need a sound device.
    private static var output: PracticePlayer.Output {
        #if DEBUG
            if UITestLibrary.isActive { return .offline }
        #endif
        return .speakers
    }
}

extension PlayerModel {
    /// Whether the song failed to load: nothing to play or to mix.
    var cannotPlay: Bool {
        if case .failed = phase { true } else { false }
    }

    /// Slower or Faster, a step of the practice method's tempos at a time.
    func nudgeSpeed(_ nudge: SpeedNudge) {
        let fullSpeed = song.info.fullSpeedBPM
        speed = SongSettings.speed(
            speed, nudged: nudge, stepBPM: AppSettings.rules.tempoUp(forFullSpeed: fullSpeed),
            fullSpeedBPM: fullSpeed)
    }
}
