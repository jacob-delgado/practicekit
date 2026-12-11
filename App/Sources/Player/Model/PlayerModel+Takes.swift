import AppKit
import AudioEngine
import Foundation
import Library

/// What is recorded along with the song: nothing, a take, or a take of a
/// session's run, armed to start with Play once the microphone is
/// allowed. A take answers one pass of the loop, so it ends as the loop
/// wraps past the pass it began in; a run's ends too as the run is marked.
enum RecordingAlong: Equatable {
    case off
    /// Arming a take of the run, the microphone being asked for.
    case arming
    case armed
    case take(pass: Int)
    case run(pass: Int)

    /// Whether a take of a session's run is being recorded.
    var isTheRun: Bool {
        guard case .run = self else { return false }
        return true
    }

    /// Whether a take of a session's run is arming, armed or being
    /// recorded: what Record this run for your teacher shows checked.
    var isForTheRun: Bool {
        switch self {
        case .arming, .armed, .run: true
        case .off, .take: false
        }
    }

    /// The loop pass the take began in; nil while nothing is recorded.
    var pass: Int? {
        switch self {
        case .off, .arming, .armed: nil
        case .take(let pass), .run(let pass): pass
        }
    }
}

/// Recording the person playing along with the song, and the takes kept
/// beside it (#5).
extension PlayerModel {
    /// Whether a take is being recorded.
    var isRecording: Bool { recording.pass != nil }

    /// Starts recording (and playing, if paused) or stops and keeps the
    /// take; a take of the run armed starts as Play starts it.
    func toggleRecording() {
        guard let player else { return }
        if recording == .armed {
            startTheRun()
            return
        }
        if isRecording {
            finishRecording(player)
            return
        }
        if let refused = InputProblem.refusedMicrophone {
            recordingProblem = refused
            return
        }
        do {
            try player.startRecording(
                channel: UserDefaults.standard.integer(forKey: AppSettings.recordingInput))
            recording = .take(pass: player.completedLoopPasses)
            recordingProblem = nil
            if !isPlaying { togglePlay() }
        } catch {
            recordingProblem = .noInput
        }
    }

    /// Arms a take of a session's run, or disarms it: Play then plays the
    /// song from the top after two bars counted in, recorded from the
    /// first click, and the take stops as the run is marked. The
    /// microphone is asked for now, rather than as the song starts; the
    /// run ended while it is asked for, the take isn't armed.
    func armTheRun(_ armed: Bool) {
        guard armed else {
            if recording == .arming || recording == .armed { recording = .off }
            return
        }
        guard recording == .off else { return }
        recording = .arming
        Task {
            let allowed = await InputProblem.microphoneAllowed()
            guard recording == .arming else { return }
            recording = allowed ? .armed : .off
            recordingProblem = allowed ? nil : .microphoneNotAllowed
        }
    }

    /// Whether Play, with a take of the run armed, counts in: once the
    /// song's beats are found to count on.
    var countsInTheRun: Bool {
        guard let player else { return false }
        return countIn(from: loop?.lowerBound ?? 0, on: player) != nil
    }

    /// Starts the armed take of the run: the song from the top (of its
    /// loop, if one is set), counted in two bars on its click, recorded
    /// from the first click.
    func startTheRun() {
        guard let player else { return }
        if let refused = InputProblem.refusedMicrophone {
            recording = .off
            recordingProblem = refused
            return
        }
        let start = loop?.lowerBound ?? 0
        play(fromSeconds: start, countingIn: countIn(from: start, on: player))
        do {
            try player.startRecording(
                channel: UserDefaults.standard.integer(forKey: AppSettings.recordingInput))
            recording = .run(pass: player.completedLoopPasses)
            recordingProblem = nil
        } catch {
            recording = .off
            togglePlay()
            recordingProblem = .noInput
        }
    }

    /// Two bars counted in to the song from `seconds`, on its click and as
    /// loud as it; nil until its beats are found.
    private func countIn(from seconds: Double, on player: PracticePlayer) -> CountIn? {
        var countIn = CountIn(
            bars: 2, before: clickGrid.clicks(onBeatsAt: beatTimes), of: bar, from: seconds,
            outputFramesPerSecond: player.sampleRate / speed)
        countIn?.volume = Click.songLevel
        return countIn
    }

    /// The session's run was marked: a take of it stops and is kept.
    func runMarked() {
        guard case .run = recording, let player else { return }
        finishRecording(player)
    }

    /// The run's take can no longer be the run's, as another step begins
    /// or the song is set up otherwise: a take of it stops and is kept,
    /// and one arming or armed is not made.
    func endTheRun() {
        switch recording {
        case .arming, .armed: recording = .off
        case .run: if let player { finishRecording(player) }
        case .off, .take: break
        }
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

    /// While recording, moves the input off its thread; a recording ends
    /// when the loop wraps (the take answers one pass) or playback stops.
    func followRecording(_ player: PracticePlayer) {
        guard let pass = recording.pass else { return }
        player.drainRecording()
        if player.completedLoopPasses != pass || !isPlaying {
            finishRecording(player)
        }
    }

    /// Keeps the take being recorded as the song is left, as if recording
    /// had been stopped there: the song stops at once, and the take is
    /// saved after the screen has gone, an alert saying if it couldn't be.
    func finishRecordingOnLeaving() {
        guard isRecording, let player else { return }
        recording = .off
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

    /// Keeps the take being recorded as the app quits, saved before it
    /// goes: there is no later. Takes already saving are waited for.
    func finishRecordingOnQuit() {
        do {
            try keepRecordingAtOnce()
        } catch {
            // The app is quitting: there is no window left to say it in, nor
            // a damaged list of takes set aside, which the save returns.
        }
    }

    /// Stops the song as its folder goes to the Trash: a take being
    /// recorded is saved into the folder first, to go with it, and a setup
    /// change waiting its half second is saved now, so nothing is written
    /// after the folder has gone.
    func stopForRemoval() {
        pause()
        do {
            // A damaged list of takes set aside goes to the Trash with the
            // song, so it isn't said.
            try keepRecordingAtOnce()
        } catch {
            Self.sayTakeNotSaved(error, recordedWith: song.name)
        }
        saveNow()
    }

    /// Stops a take being recorded and saves it on the main actor, at
    /// once, returning the name a damaged list of takes was set aside as.
    @discardableResult
    private func keepRecordingAtOnce() throws -> String? {
        guard isRecording, let player else { return nil }
        recording = .off
        guard let recording = player.stopRecording() else { return nil }
        return try TakeFiles.save(recording.take(), in: song.folder, sampleRate: player.sampleRate)
    }

    /// Says that the song's list of takes was damaged and set aside as
    /// `name`, in its takes folder, where Show in Finder selects it.
    private func noteTakesDamaged(keptAs name: String) {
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

    /// Stops recording at once, then converts and saves the take off the
    /// main actor and reads the takes again.
    private func finishRecording(_ player: PracticePlayer) {
        recording = .off
        guard let recording = player.stopRecording() else { return }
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
    /// song has loaded, from when it does.
    func turnGuitarOff() {
        guitarIsOff = true
        player?.mix = heardMix
    }

    /// Brings the guitar part back: the song's own mix.
    func bringGuitarBack() {
        guitarIsOff = false
        player?.mix = heardMix
    }

    /// The mix the song plays with: its own, the guitar part muted while
    /// it is off.
    var heardMix: MixSettings {
        var heard = mix
        if guitarIsOff { heard[.other].isMuted = true }
        return heard
    }

    /// "Take 2, from 0:12 at 75%".
    func describe(_ kept: TakeFiles.Kept, number: Int) -> String {
        let from = WaveformView.clock(
            Double(kept.take.sourceStart) / max(1, player?.sampleRate ?? 1))
        let speed = Int((kept.take.speed * 100).rounded())
        return "Take \(number), from \(from)" + (speed == 100 ? "" : " at \(speed)%")
    }
}

/// Takes being converted and saved off the main actor. Quitting waits for
/// them, up to ten seconds, so a take stopped just before Quit is kept.
enum TakeSaves {
    private static let pending: DispatchGroup = {
        let group = DispatchGroup()
        // Registered with the first save. It runs on the main thread as the
        // app quits, before it exits; the saves never need the main thread.
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: nil
        ) { _ in
            _ = group.wait(timeout: .now() + 10)
        }
        return group
    }()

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
