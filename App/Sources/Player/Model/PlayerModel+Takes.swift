import Accessibility
import AppKit
import AudioEngine
import Foundation
import Library
import Practice
import SwiftUI

/// Recording the person playing along with the song, and the takes kept
/// beside it (#5).
extension PlayerModel {
    /// Whether a take is being recorded.
    var isRecording: Bool { playback.isRecording }

    /// Record: starts recording (and playing, if paused) or stops and
    /// keeps the take; a take of the run armed starts as Play starts it.
    /// While a setlist waits to open its next song, Record opens it, as
    /// Play does: a take begun there would end with the song as it went.
    func toggleRecording() {
        guard let player else { return }
        if !playback.isRecording, !playback.isRunArmed {
            if !isPlaying, let playInstead { return playInstead() }
            guard practicing != nil else {
                let refusal = Self.nobodyPracticing
                takeProblem = refusal
                // Said, as the takes it shows with may be out of sight.
                AccessibilityNotification.Announcement(refusal).post()
                return
            }
            if let refused = InputProblem.refusedMicrophone {
                recordingProblem = refused
                return
            }
        }
        // Before Play's seek, which counts a loop that played its times again.
        let halt = player.halt
        let pass = RecordingAlong.Pass(begunAfter: player.completedLoopPasses, halt: halt)
        switch changePlayback({ $0.record(answering: pass, after: halt) }) {
        case .takeBegins(let start, let replaced):
            beginTake(on: player, playingFrom: start, replacing: replaced)
        case .takeEnds: keepTake(from: player)
        case .startTheRun: startTheRun(on: player)
        }
    }

    /// The take Record began: its input starts, and the song plays from
    /// `start` if it was paused; an input that can't start leaves what
    /// waited before, `replaced`, as it was.
    private func beginTake(
        on player: PracticePlayer, playingFrom start: SongPlayback.Start?,
        replacing replaced: RecordingAlong.RunTake
    ) {
        do {
            try startInput(on: player)
        } catch {
            // Before the pause, which ends what a Play would have begun.
            songClick.inputFailedToStart()
            do {
                try changePlayback { playback throws(Refusal) in
                    try playback.takeFailedToStart(playingFrom: start, replacing: replaced)
                }
            } catch {
                Self.nothingToDo(error)
            }
            recordingProblem = .noInput
            return
        }
        recordingProblem = nil
        if let start { startPlaying(player, from: start) }
    }

    /// Arms a take of a session's run, or disarms it: Play then plays the
    /// song from the top after two bars counted in, recorded from the
    /// first click, and the take stops as the run is marked. The
    /// microphone is asked for now, rather than as the song starts; the
    /// run ended while it is asked for, the take isn't armed.
    func armTheRun(_ armed: Bool) {
        do {
            guard armed else {
                return try changePlayback { playback throws(Refusal) in
                    try playback.disarmTheRun()
                }
            }
            try changePlayback { playback throws(Refusal) in try playback.armTheRun() }
        } catch {
            return Self.nothingToDo(error)
        }
        Task { runArming(answered: await InputProblem.microphoneAllowed()) }
    }

    /// The microphone answered for the run's take arming: armed, or not
    /// and why said; nothing once the run is no longer arming.
    private func runArming(answered allowed: Bool) {
        do {
            try changePlayback { playback throws(Refusal) in
                try playback.microphoneAnswered(allowed: allowed)
            }
        } catch {
            return Self.nothingToDo(error)
        }
        recordingProblem = allowed ? nil : .microphoneNotAllowed
    }

    /// Whether Play, with a take of the run armed, counts in: once the
    /// song's beats are found to count on.
    var countsInTheRun: Bool {
        guard let player else { return false }
        return countIn(from: loop?.lowerBound ?? 0, on: player) != nil
    }

    /// Starts the armed take of the run: the song from the top (of its
    /// loop, if one is set), counted in two bars on its click, recorded
    /// from the first click. Only Play or Record start it, with the run's
    /// take armed.
    private func startTheRun(on player: PracticePlayer) {
        if let refused = InputProblem.refusedMicrophone {
            disarmTheRun()
            recordingProblem = refused
            return
        }
        let start = loop?.lowerBound ?? 0
        // Before Play's seek, which counts a loop that played its times again.
        let pass = RecordingAlong.Pass(
            begunAfter: player.completedLoopPasses, halt: player.halt)
        do {
            try changePlayback { playback throws(Refusal) in
                try playback.startTheRun(answering: pass)
            }
        } catch {
            return Self.nothingToDo(error)
        }
        runCountedInFrom = start
        // Played before the input starts, so the take is placed by a block
        // after the seek to the top.
        play(
            fromFrame: Int(start * player.sampleRate), countingIn: countIn(from: start, on: player),
            on: player)
        guard startTheRunsInput(on: player) else { return }
        playsOnItsBeats()
    }

    /// Counts the song in again from song frame `frame`, moved there or
    /// changed in its loop while it was counted in, as `move` said
    /// (``SongPlayback/movedCountingIn()``,
    /// ``SongPlayback/loopChangedCountingIn()``). The run's take is
    /// recorded again from the new count-in's first click, and any other
    /// take ends there and is kept.
    func countInAgain(
        fromFrame frame: Int, on player: PracticePlayer, after move: SongPlayback.MoveCountingIn
    ) {
        switch move {
        case .noTake: break
        case .takeEnds: keepTake(from: player)
        // None of the song was heard to keep.
        case .runCountsInAgain: _ = player.stopRecording()
        }
        let start = min(max(0, frame), Int(durationSeconds * player.sampleRate))
        let seconds = Double(start) / player.sampleRate
        // Played before the input starts, so the take is placed by a block
        // after the seek.
        play(fromFrame: start, countingIn: countIn(from: seconds, on: player), on: player)
        guard move == .runCountsInAgain else { return }
        runCountedInFrom = seconds
        if let notWhole = runNotTheWholeSongSaid {
            AccessibilityNotification.Announcement(notWhole).post()
        }
        startTheRunsInput(on: player)
    }

    /// What the coach says of the run's take counted in too far into the
    /// song for a clean run to count as the whole song's, with no loop
    /// (``ColdRunPrompt/notTheWholeSong(from:after:)``), after what this
    /// player played since the last run: a click in the count-in counts
    /// it in from there, and nothing else would say why the run didn't
    /// count. Nil otherwise.
    var runNotTheWholeSongSaid: String? {
        guard playback.isTheRun, loop == nil else { return nil }
        return ColdRunPrompt.notTheWholeSong(
            from: runCountedInFrom,
            after: playedSinceRun
                ?? PlayedSinceLastRun(songSeconds: durationSeconds, leeway: barSeconds))
    }

    /// Starts the input of the run's take, its song just played: recorded
    /// from the count-in's first click. One that can't start pauses the
    /// song, the take not made, and says why. Returns whether it started.
    @discardableResult
    private func startTheRunsInput(on player: PracticePlayer) -> Bool {
        do {
            try startInput(on: player)
        } catch {
            // Before the pause, which ends what Play began: a click played
            // on over the paused song plays on again.
            songClick.inputFailedToStart()
            do {
                try changePlayback { playback throws(Refusal) in try playback.runFailedToStart() }
            } catch {
                Self.nothingToDo(error)
            }
            // Paused again, from playing or from the count-in just begun.
            player.pause()
            recordingProblem = .noInput
            return false
        }
        recordingProblem = nil
        return true
    }

    /// Starts recording the input chosen in Settings along with the song.
    /// A UI test's input that can't start throws as a device gone does.
    private func startInput(on player: PracticePlayer) throws(PracticePlayer.RecordingFailure) {
        #if DEBUG
            if UITestLibrary.isActive, UITestLibrary.inputFailsToStart { throw .noInput }
        #endif
        try player.startRecording(
            channel: AppSettings.store.integer(forKey: AppSettings.recordingInput))
    }

    /// The run's take, arming or armed, isn't made.
    private func disarmTheRun() {
        do {
            try changePlayback { playback throws(Refusal) in try playback.disarmTheRun() }
        } catch {
            Self.nothingToDo(error)
        }
    }

    /// Two bars counted in to the song from `seconds`, on its click and as
    /// loud as it is set, on or off; nil until its beats are found.
    private func countIn(from seconds: Double, on player: PracticePlayer) -> CountIn? {
        CountIn(
            bars: 2, before: clickGrid.clicks(onBeatsAt: beatTimes), of: bar, from: seconds,
            outputFramesPerSecond: player.sampleRate / speed, loudAs: songClick.setting)
    }

    /// The session's run was marked: a take of it stops and is kept.
    func runMarked() {
        guard let player else { return }
        do {
            try changePlayback { playback throws(Refusal) in try playback.runMarked() }
        } catch {
            return Self.nothingToDo(error)
        }
        keepTake(from: player)
    }

    /// The run's take can no longer be the run's, as another step begins
    /// or the song is set up otherwise: a take of it stops and is kept,
    /// and one arming or armed is not made.
    func endTheRun() {
        let ending: SongPlayback.TakeEnding
        do {
            ending = try changePlayback { playback throws(Refusal) in try playback.endTheRun() }
        } catch {
            return Self.nothingToDo(error)
        }
        if ending == .takeEnds, let player { keepTake(from: player) }
    }

    /// Why Record does nothing while nobody practices, and what to do: a
    /// take is kept for the person who recorded it, and the window's
    /// notice says how to read the people again. It says, as
    /// ``takesKeptForTheirPlayer`` does in its place, that the person's
    /// takes are kept.
    static let nobodyPracticing =
        "Can't record until PracticeKit knows who's practicing: each take is kept for the "
        + "person who played it. The notice at the bottom of the window says how to fix that. "
        + "Your takes are safe, and show here again then."

    /// What the takes area says while nobody practices, as it lists none,
    /// until Record says why it can't: the person's are kept, not gone.
    static let takesKeptForTheirPlayer =
        "Any takes recorded along with this song are kept, and show here again once "
        + "PracticeKit knows who's practicing."

    /// Plays the person's take `id` along with the song, or not.
    func setHeard(_ heard: Bool, take id: UUID) {
        guard let person = practicing?.id else { return }
        attempt("Couldn't change the take") {
            try TakeFiles.setHeard(heard, for: id, recordedBy: person, in: song.folder)
        }
        loadTakes()
    }

    /// Deletes the person's take `id`.
    func deleteTake(_ id: UUID) {
        guard let person = practicing?.id else { return }
        attempt("Couldn't delete the take") {
            try TakeFiles.delete(id, recordedBy: person, in: song.folder)
        }
        loadTakes()
    }

    /// Does `change` to the takes, saying so with `failure` when it fails.
    private func attempt(_ failure: String, _ change: () throws -> Void) {
        do {
            try change()
            takeProblem = nil
        } catch {
            takeProblem =
                "\(failure). Check that your Mac has free space and your library's drive is connected, then try again."
        }
    }

    /// Reads the person's takes of the song off the main actor and plays
    /// the heard ones along; takes already read keep their sound rather
    /// than read it again. A load asked for meanwhile lands instead of this
    /// one. With nobody practicing there are none. Notes whether anyone
    /// else among the people keeps takes of the song, to say theirs show
    /// only to them.
    func loadTakes() {
        guard let player, let person = practicing?.id else { return }
        takesLoad += 1
        let load = takesLoad
        let known = Dictionary(takes.map { ($0.take.id, $0.take) }) { first, _ in first }
        let folder = song.folder
        let rate = player.sampleRate
        let theirs = problems.owned(by: practicing)
        let people = people()
        Task { [self] in
            let (loaded, othersRecorded) = await Task.detached(priority: .userInitiated) {
                let loaded = Result { () throws(SongFile.Failure) in
                    try TakeFiles.load(
                        recordedBy: person, from: folder, sampleRate: rate, reusing: known)
                }
                return (
                    loaded, TakeFiles.othersRecorded(besides: person, among: people, in: folder)
                )
            }.value
            guard load == takesLoad, self.player === player else { return }
            self.othersRecorded = othersRecorded
            switch loaded {
            case .success(let loaded): show(loaded.kept, unreadable: loaded.unreadable, in: player)
            case .failure(let failure):
                // A damaged list was set aside: the song has no takes now.
                if case .damaged = failure { show([], unreadable: [], in: player) }
                theirs.songFileFailed(
                    "\(song.name)'s takes",
                    file: TakeFiles.listFile(recordedBy: person, in: song.folder), failure
                ) { [weak self] in
                    self?.loadTakes()
                }
            }
        }
    }

    /// Lists the takes, and plays the heard ones along.
    private func show(
        _ kept: [TakeFiles.Kept], unreadable: [TakeFiles.Listed], in player: PracticePlayer
    ) {
        takes = kept
        unreadableTakes = unreadable
        player.use(TakeList(kept.filter(\.isHeard).map(\.take)))
    }

    /// The song was moved elsewhere, not by Play or Record: a take being
    /// recorded ends there and is kept, as the rest of it would play
    /// against the wrong place.
    func endTakeAtSeek() {
        guard let player, changePlayback({ $0.movedElsewhere() }) == .takeEnds else { return }
        // A move by key or on the waveform: the Record button changes
        // without a word.
        if keepTake(from: player) {
            AccessibilityNotification.Announcement(
                "Recording stopped as the song moved. Your take is kept."
            ).post()
        }
    }

    /// While recording, moves the input off its thread; a take ends as
    /// the loop moves on from the pass it answers, or counts its passes
    /// again.
    func followTake(on player: PracticePlayer) {
        guard isRecording else { return }
        player.drainRecording()
        let passes = player.completedLoopPasses
        switch changePlayback({ $0.loopPlayed(times: passes) }) {
        case nil: break
        case .atTheLoopsEnd: keep(player.stopRecordingAtTheLoopsEnd(), from: player)
        case .whereTheSongIs: keepTake(from: player)
        }
    }

    /// Ends the take being recorded as the song is left, the person
    /// practicing changes or the app quits, as if recording had been
    /// stopped there, and saves it off the main actor (``TakeSaves``);
    /// returns the work, for Quit to wait for (``QuitSaves``). One that
    /// can't be saved is said in the window's notice, Try Again saving
    /// it, so neither leaving nor Quit loses it without a word; known as
    /// its save was, so a take the person accepted losing while it was
    /// still being saved isn't asked about again.
    @discardableResult
    func finishRecording() -> Task<Void, Never>? {
        guard let player, endTakeAtOnce() else { return nil }
        pause()
        guard let recording = player.stopRecording(), let person = takeOwnerID() else { return nil }
        // When it stopped, kept through a save that ends after its
        // recorder's removal, and through Try Again.
        let stopped = Date.now
        // Neither the save nor its Try Again holds on to the player.
        let (song, sampleRate) = (song, player.sampleRate)
        // The recorder's, so it goes with them if they're removed, and
        // reads as theirs, never the next person's, once someone else is
        // chosen; so does a list of theirs set aside.
        let theirs = problems.owned(by: practicing)
        let notSaved = LibraryProblems.Problem.notSaved(
            "your take recorded along with \(song.name)",
            several: "of your takes recorded along with \(song.name)", naming: song.name)
        let take = UUID()
        let saving = TakeSaves.save(
            recording, recordedBy: person, at: stopped, in: song.folder, sampleRate: sampleRate,
            as: take)
        return Task {
            do {
                if let setAside = try await saving.value {
                    Self.noteTakesDamaged(
                        keptAs: setAside, of: song, recordedBy: person, in: theirs)
                }
            } catch {
                theirs.say(notSaved, as: take, failedWith: error) {
                    let setAside = try TakeFiles.save(
                        recording.take(), recordedBy: person, at: stopped, in: song.folder,
                        sampleRate: sampleRate)
                    if let setAside {
                        Self.noteTakesDamaged(
                            keptAs: setAside, of: song, recordedBy: person, in: theirs)
                    }
                }
            }
        }
    }

    /// Stops the song as its folder goes to the Trash: a take being
    /// recorded is saved into the folder first, to go with it, and a setup
    /// change waiting its half second is saved now, so nothing is written
    /// after the folder has gone.
    func stopForRemoval() {
        // The sound first: the take saves before the model pauses, so the
        // pause doesn't end it too, and the song would otherwise play on
        // through the save and an alert saying it failed.
        player?.pause()
        do {
            // A damaged list of takes set aside goes to the Trash with the
            // song, so it isn't said.
            try keepRecordingAtOnce()
        } catch {
            Self.sayTakeNotSaved(error, recordedWith: song.name)
        }
        pause()
        saveNow()
    }

    /// Stops a take being recorded and saves it on the main actor, at
    /// once, returning the name a damaged list of takes was set aside as.
    @discardableResult
    private func keepRecordingAtOnce() throws -> String? {
        guard let player, endTakeAtOnce() else { return nil }
        guard let recording = player.stopRecording(), let person = takeOwnerID() else { return nil }
        return try TakeFiles.save(
            recording.take(), recordedBy: person, in: song.folder, sampleRate: player.sampleRate)
    }

    /// Whose a take being kept is, by ID: the person practicing's, as
    /// Record refuses while nobody does; reported as a mistake if nobody
    /// does.
    private func takeOwnerID() -> UUID? {
        guard let practicing else {
            Mistake.report("A take was recorded while nobody was practicing")
            return nil
        }
        return practicing.id
    }

    /// Ends the take being recorded, if one is, for the caller to stop the
    /// input and keep it as it must, as the song is left or goes; returns
    /// whether one was.
    private func endTakeAtOnce() -> Bool {
        guard isRecording else { return false }
        do {
            try changePlayback { playback throws(Refusal) in try playback.endTake() }
        } catch {
            Self.nothingToDo(error)
            return false
        }
        return true
    }

    /// Says to the person `person`, in `problems`, theirs, that their list
    /// of `song`'s takes was damaged and set aside as `name`, beside it,
    /// where Show in Finder selects it.
    private static func noteTakesDamaged(
        keptAs name: String, of song: Song, recordedBy person: UUID, in problems: PersonProblems
    ) {
        problems.noteDamaged(
            "\(song.name)'s takes", keptAs: name,
            in: TakeFiles.folder(recordedBy: person, in: song.folder))
    }

    /// Says in an alert that the take recorded along with the song `name`
    /// couldn't be saved, for `error`, its screen gone.
    private static func sayTakeNotSaved(_ error: any Error, recordedWith name: String) {
        let alert = NSAlert()
        alert.messageText = "Couldn't Save the Take"
        alert.informativeText = "The take recorded along with \(name) " + takeNotSaved(error)
        alert.runModal()
    }

    /// Why a take wasn't saved, and what to do, ending a sentence that
    /// names it: "couldn't be saved: its song's folder is gone…".
    private static func takeNotSaved(_ error: any Error) -> String {
        if case TakeFiles.SaveFailure.songFolderGone = error {
            return "couldn't be saved: the song's folder is gone, moved in Finder or to the "
                + "Trash. Put the folder back in your library to record along with it again."
        }
        return "couldn't be saved. Check that your Mac has free space and your library's drive "
            + "is connected, then record it again."
    }

    /// Stops recording at once, the take having ended where the song is,
    /// then keeps it. Returns whether there was one to keep.
    @discardableResult
    func keepTake(from player: PracticePlayer) -> Bool {
        keep(player.stopRecording(), from: player)
    }

    /// Converts `recording`, stopped on `player`, and saves it off the main
    /// actor, then reads the takes again. Returns whether there was one
    /// to keep.
    @discardableResult
    private func keep(_ recording: Recording?, from player: PracticePlayer) -> Bool {
        guard let recording, let person = takeOwnerID() else { return false }
        let saving = TakeSaves.save(
            recording, recordedBy: person, in: song.folder, sampleRate: player.sampleRate)
        let theirs = problems.owned(by: practicing)
        Task {
            do {
                if let setAside = try await saving.value {
                    Self.noteTakesDamaged(
                        keptAs: setAside, of: song, recordedBy: person, in: theirs)
                }
                takeProblem = nil
            } catch {
                takeProblem = "The take " + Self.takeNotSaved(error)
            }
            loadTakes()
        }
        return true
    }

    /// Mutes the guitar part (Guitar & Other) for this play only and plays,
    /// for playing the part yourself through the rig.
    func playWithGuitarOff() {
        turnGuitarOff()
        if guitarIsOff, !isPlaying { togglePlay() }
    }

    /// Mutes the guitar part (Guitar & Other) until it is brought back or
    /// the mix changes, leaving the song's saved mix as it is; before the
    /// song has loaded, from when it does. While a session's step holds
    /// its set-up here, the guitar is off for the step's run, as the step
    /// holds it, and the step is told.
    func turnGuitarOff() {
        guard runMix == .saved else { return }
        guard let stepChanged = testSetUpChanged else {
            runMix = .guitarOff
            return
        }
        runMix = .guitarOffForTheTest(bandHeard: false)
        stepChanged(testSetUpHeld)
    }

    /// Brings the guitar part back: the song's own mix. A session step's
    /// guitar off for a test ends too, and the step is told.
    func bringGuitarBack() {
        let before = testSetUpHeld
        runMix = .saved
        if testSetUpHeld != before { testSetUpChanged?(testSetUpHeld) }
    }

    /// Whether the guitar part is off for playing along.
    var guitarIsOff: Bool { runMix.guitarIsOff }

    /// The mix the song plays with: its own, the guitar part muted while
    /// it is off, and the band heard while a run that tests it is set up.
    var heardMix: MixSettings { runMix.heard(mix) }

    /// "Take 2, from 0:12 at 75%".
    func describe(_ kept: TakeFiles.Kept, number: Int) -> String {
        let from = WaveformView.clock(
            Double(kept.take.sourceStart) / max(1, player?.sampleRate ?? 1))
        let speed = Int((kept.take.speed * 100).rounded())
        return "Take \(number), from \(from)" + (speed == 100 ? "" : " at \(speed)%")
    }
}
