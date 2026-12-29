import AppKit
import Foundation
import Journal
import Observation

/// A window's part in a switch of who's practicing (``PersonSwitcher``):
/// all it sounds stops, the song open saves what was played, the person's
/// sheets close, and its ``PersonModels`` is built anew for the one chosen.
/// Its session, summary and all, holds who's practicing until it closes.
@MainActor
@Observable
final class WindowModels: PersonSwitchParticipant {
    /// All the window keeps for the person practicing.
    private(set) var personal: PersonModels
    let sessions: SessionFlow
    /// Play's rig, on the person practicing's rigs.
    let play: PlayModel
    let looper: LooperModel
    let playAlong: PlayAlongModel
    let scaleListener: ScaleListener
    /// When the guitar was tuned at launch, in any window, by the person
    /// practicing, which Today plans from.
    @ObservationIgnored var launchTunedAt: Date? {
        didSet { personal.today.launchTunedAt = launchTunedAt }
    }
    /// The song open in the window, while it is.
    @ObservationIgnored private weak var player: PlayerModel?
    @ObservationIgnored private let library: OpenLibrary
    @ObservationIgnored private let journal: OpenJournal
    @ObservationIgnored private let offline: Bool

    /// The window's part on `library` and `journal`, silent and away from
    /// devices when `offline`: nothing is read until the window joins the
    /// switch.
    init(on library: OpenLibrary, journal: OpenJournal, offline: Bool) {
        self.library = library
        self.journal = journal
        self.offline = offline
        personal = PersonModels(
            for: journal.people.current, on: library, journal: journal.journal,
            preferences: journal.preferences, offline: offline)
        sessions = SessionFlow(journal: journal.journal, preferences: journal.preferences)
        let preferences = journal.preferences
        let play = PlayModel(
            journal: journal.journal, problems: library.problems, offline: offline,
            guitarInput: { preferences.guitarInput })
        self.play = play
        looper = LooperModel(play: play, offline: offline)
        playAlong = PlayAlongModel(offline: offline, pitchOfA: { preferences.pitchOfA })
        scaleListener = ScaleListener(offline: offline, pitchOfA: { preferences.pitchOfA })
        QuitSaves.shared.join(self)
    }

    /// Saves for Quit what waits to be saved (``QuitSaves``): the song
    /// open's change and Play's rig change waiting their half second.
    /// Nothing the person sees changes, as Quit may yet be cancelled.
    func saveForQuit() {
        player?.saveNow()
        play.saveRigsNow()
    }

    /// Ends for Quit what quitting ends, saving it: the take being
    /// recorded, returned as its save off the main actor for Quit to wait
    /// for, the playing so far, the session and a quiz left part-way.
    func endForQuit() -> Task<Void, Never>? {
        let take = player?.finishRecording()
        player?.reportPlaying()
        sessions.interrupt()
        personal.quiz.leave()
        return take
    }

    /// What leaving the library would end in the window, in the person's
    /// words: the session under way, the take being recorded.
    var goingOn: [String] {
        var going: [String] = []
        if sessions.isUnderway { going.append("your practice session") }
        if let player, player.isRecording {
            going.append("the take being recorded along with \(player.song.name)")
        }
        return going
    }

    /// The window is gone, or built anew on the journal opened afresh for
    /// another library: Play's rig change waiting its half second is
    /// saved, as nothing is left to save it after, and Today's reload
    /// under way stops, so what it read never goes on to be written (a
    /// goal it found met) through the journal replaced, beside the one
    /// opened afresh.
    func windowGone() {
        play.saveRigsNow()
        personal.today.stopReading()
    }

    /// The song open in the window, for a pedal to play, while it is.
    var openSong: PlayerModel? { player }

    /// `player`'s song opened in the window.
    func songOpened(_ player: PlayerModel) {
        self.player = player
    }

    /// `player`'s song closed; a song opened since stays.
    func songClosed(_ player: PlayerModel) {
        if self.player === player { self.player = nil }
    }

    /// How the window's session holds who's practicing: running, or
    /// stopped with its summary showing; nil with none open.
    var hold: SessionHold? {
        guard let session = sessions.session else { return nil }
        return session.isEnded ? .summaryShowing : .running
    }

    /// The window, once its models are drawn in it: brought forward to show
    /// the session that holds who's practicing.
    @ObservationIgnored weak var window: NSWindow?

    func showSession() {
        window?.makeKeyAndOrderFront(nil)
    }

    func endSessionForRemoval() {
        sessions.endForRemoval()
    }

    func take(_ stage: PersonSwitch.Stage, toward person: Person?) {
        switch stage {
        case .stopping: stop()
        case .saving: save()
        case .closing: close()
        case .building: build(for: person)
        }
    }

    /// Stops all the window sounds. A take being recorded is ended as on
    /// leaving its song, whose screen is about to go: if it can't be
    /// saved, the notice says so, with Try Again.
    private func stop() {
        player?.finishRecording()
        player?.pause()
        personal.setlistRun?.stop()
        personal.setlistRun = nil
        looper.stopAndClear()
        play.stop()
        playAlong.stop()
        scaleListener.stopForSwitch()
        personal.stopSounds()
    }

    /// The song open keeps what was played for whoever played it, Play's
    /// rig change waiting its half second is saved as theirs, and the quiz
    /// left part-way is kept as theirs.
    private func save() {
        if let player {
            player.reportPlaying()
            player.saveNow()
        }
        play.saveRigsNow()
        personal.quiz.leave()
    }

    /// Stops Today's reload under way, closes the sheet the window
    /// presents for the person, their report, and lets go of the song
    /// open, whose screen closes as everything is built anew: a pedal
    /// pressed meanwhile reaches no song.
    private func close() {
        personal.today.stopReading()
        personal.reportSharing.person = nil
        player = nil
    }

    /// Builds all the window keeps for `person`: as the window joins, the
    /// models it was made with are for them already, and only read.
    private func build(for person: Person?) {
        if personal.person?.id != person?.id {
            // The launch tuning was someone else's: the tuner says if it
            // is this person's too.
            personal = PersonModels(
                for: person, on: library, journal: journal.journal,
                preferences: journal.preferences, offline: offline)
        }
        personal.read()
        play.follow(person)
    }
}
