import AppKit
import AudioEngine
import Foundation
import Library
import os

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
        // Played before the input starts, so the take is placed by a block
        // after the seek to the top.
        play(fromSeconds: start, countingIn: countIn(from: start, on: player), on: player)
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
            return
        }
        recordingProblem = nil
        playsOnItsBeats()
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

    /// Plays take `id` along with the song, or not.
    func setHeard(_ heard: Bool, take id: UUID) {
        attempt("Couldn't change the take") {
            try TakeFiles.setHeard(heard, for: id, in: song.folder)
        }
        loadTakes()
    }

    /// Deletes take `id`.
    func deleteTake(_ id: UUID) {
        attempt("Couldn't delete the take") { try TakeFiles.delete(id, in: song.folder) }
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

    /// Reads the song's takes off the main actor and plays the heard ones
    /// along; takes already read keep their sound rather than read it
    /// again. A load asked for meanwhile lands instead of this one.
    func loadTakes() {
        guard let player else { return }
        takesLoad += 1
        let load = takesLoad
        let known = Dictionary(takes.map { ($0.take.id, $0.take) }) { first, _ in first }
        let folder = song.folder
        let rate = player.sampleRate
        Task { [self] in
            let loaded = await Task.detached(priority: .userInitiated) {
                Result { () throws(SongFile.Failure) in
                    try TakeFiles.load(from: folder, sampleRate: rate, reusing: known)
                }
            }.value
            guard load == takesLoad, self.player === player else { return }
            switch loaded {
            case .success(let loaded): show(loaded.kept, unreadable: loaded.unreadable, in: player)
            case .failure(let failure):
                // A damaged list was set aside: the song has no takes now.
                if case .damaged = failure { show([], unreadable: [], in: player) }
                problems.songFileFailed(
                    "\(song.name)'s takes", file: TakeFiles.index(in: song.folder), failure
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
        keepTake(from: player)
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

    /// Keeps the take being recorded as the song is left, as if recording
    /// had been stopped there: the song stops at once, and the take is
    /// saved after the screen has gone, an alert saying if it couldn't be.
    func finishRecordingOnLeaving() {
        guard let player, endTakeAtOnce() else { return }
        pause()
        guard let recording = player.stopRecording() else { return }
        let name = song.name
        let saving = TakeSaves.save(recording, in: song.folder, sampleRate: player.sampleRate)
        Task {
            do {
                if let setAside = try await saving.value {
                    noteTakesDamaged(keptAs: setAside)
                }
            } catch {
                Self.sayTakeNotSaved(error, recordedWith: name)
            }
        }
    }

    /// Ends the take being recorded as the app quits, and saves it off
    /// the main actor (``TakeSaves``); returns the work, for Quit to wait
    /// for (``QuitSaves``). One that can't be saved is said in the
    /// window's notice, Try Again saving it, so Quit asks before it's lost.
    func finishRecordingForQuit() -> Task<Void, Never>? {
        guard let player, endTakeAtOnce() else { return nil }
        pause()
        guard let recording = player.stopRecording() else { return nil }
        // Neither the save nor its Try Again holds on to the player.
        let (song, problems, sampleRate) = (song, problems, player.sampleRate)
        let notSaved = LibraryProblems.Problem.notSaved("the take recorded along with \(song.name)")
        let saving = TakeSaves.save(recording, in: song.folder, sampleRate: sampleRate)
        return Task {
            do {
                if let setAside = try await saving.value {
                    Self.noteTakesDamaged(keptAs: setAside, of: song, in: problems)
                }
            } catch {
                problems.say(notSaved, failedWith: error) {
                    let setAside = try TakeFiles.save(
                        recording.take(), in: song.folder, sampleRate: sampleRate)
                    if let setAside {
                        Self.noteTakesDamaged(keptAs: setAside, of: song, in: problems)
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
        guard let recording = player.stopRecording() else { return nil }
        return try TakeFiles.save(recording.take(), in: song.folder, sampleRate: player.sampleRate)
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

    /// Says that the song's list of takes was damaged and set aside as
    /// `name`, in its takes folder, where Show in Finder selects it.
    private func noteTakesDamaged(keptAs name: String) {
        Self.noteTakesDamaged(keptAs: name, of: song, in: problems)
    }

    /// Says in `problems` that `song`'s list of takes was damaged and set
    /// aside as `name`, in its takes folder.
    private static func noteTakesDamaged(
        keptAs name: String, of song: Song, in problems: LibraryProblems
    ) {
        problems.noteDamaged(
            "\(song.name)'s takes", keptAs: name,
            in: TakeFiles.index(in: song.folder).deletingLastPathComponent())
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
    /// then keeps it.
    func keepTake(from player: PracticePlayer) {
        keep(player.stopRecording(), from: player)
    }

    /// Converts `recording`, stopped on `player`, and saves it off the main
    /// actor, then reads the takes again.
    private func keep(_ recording: Recording?, from player: PracticePlayer) {
        guard let recording else { return }
        let saving = TakeSaves.save(recording, in: song.folder, sampleRate: player.sampleRate)
        Task {
            do {
                if let setAside = try await saving.value {
                    noteTakesDamaged(keptAs: setAside)
                }
                takeProblem = nil
            } catch {
                takeProblem = "The take " + Self.takeNotSaved(error)
            }
            loadTakes()
        }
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

/// Takes being converted and saved off the main actor. Quit waits for
/// them (``QuitSaves``), so a take stopped just before Quit is kept.
enum TakeSaves {
    private static let pending = DispatchGroup()

    /// Waits until every take being saved is, `limit` at most: a drive
    /// that hangs mustn't hold Quit up for good. Returns whether they all
    /// were. Whichever comes first answers: the group's own notice, or
    /// the deadline, both GCD's, as the saves are counted in a group.
    static func allSaved(within limit: DispatchTimeInterval = .seconds(10)) async -> Bool {
        await withCheckedContinuation { (answer: CheckedContinuation<Bool, Never>) in
            let unanswered = OSAllocatedUnfairLock<CheckedContinuation<Bool, Never>?>(
                initialState: answer)
            let reply = { @Sendable (saved: Bool) in
                let waiting = unanswered.withLock { waiting in
                    defer { waiting = nil }
                    return waiting
                }
                waiting?.resume(returning: saved)
            }
            pending.notify(queue: .global()) { reply(true) }
            DispatchQueue.global().asyncAfter(deadline: .now() + limit) { reply(false) }
        }
    }

    /// Converts `recording` to the song's rate and saves it beside the song
    /// in `folder`, counted from now until it is written. The task gives
    /// the name a damaged list of takes was set aside as, if one was.
    static func save(
        _ recording: Recording, in folder: URL, sampleRate: Double
    ) -> Task<String?, any Error> {
        pending.enter()
        return Task.detached(priority: .userInitiated) {
            defer { pending.leave() }
            return try TakeFiles.save(recording.take(), in: folder, sampleRate: sampleRate)
        }
    }
}
