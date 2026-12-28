import Audio
import AudioEngine
import Foundation
import Journal
import Library
import PracticeVocabulary

/// Keeping the person practicing's setup of the song (mix, speed, key,
/// tuning correction, the click) in the journal (#29), theirs alone, so it
/// reopens as they left it; and the click's bar, the song's, the same for
/// everyone.
extension PlayerModel {
    /// The person's setup as the journal last kept it, read or saved:
    /// unread until the song loads; not read, while its read failed, when
    /// the song plays as it is, `playing`, and a change is saved only once
    /// what was saved can be read, over it.
    enum KeptSetup: Equatable {
        case unread
        case notRead(playing: SongSettings)
        case kept(SongSettings)
    }

    /// The setup as it is now, to save.
    var currentSettings: SongSettings {
        SongSettings(
            mix: mix, speed: keptSpeed ?? speed, keyShift: keptKey ?? keyShift,
            correctsTuning: correctsTuning, click: songClick.setting)
    }

    /// Reads the person practicing's setup of the song from the journal and
    /// plays it. The stems' stored gain is applied first: a song whose
    /// setup can't be read plays at the level of one never set up. While a
    /// session's step holds Key for a test, the Key kept is kept to come
    /// back to. A read that fails is said, with Try Again, which reads it
    /// again; until then the song plays as it is, and a change made
    /// meanwhile is kept over what is read, and saved. A change held so
    /// for Try Again, by this window or any other, is saved first, so
    /// the read holds it. With nobody practicing, the song plays as
    /// recorded.
    func readSetup() {
        let storedGain = stems.gainToUndo
        if mix.storedGain != storedGain { mix.storedGain = storedGain }
        guard let person else { return }
        let (journal, id) = (journal, song.id)
        let setup = SetupOf(song: id)
        problems.owned(by: practicing).saveHeld(
            before: .notSaved(SongSettings.whatItKeeps, ofSong: song.name, subject: setup))
        let readAgain: @MainActor () -> Void = { [weak self] in self?.readSetup() }
        let read = problems.owned(by: practicing).read(
            .notRead("\(song.name)'s \(SongSettings.whatItKeeps)"), readAgain: readAgain
        ) { try journal.songSettings(of: id, for: person) }
        guard let read else {
            if keptSetup == .unread { keptSetup = .notRead(playing: currentSettings) }
            return
        }
        pendingSave?.cancel()
        pendingSave = nil
        let changed = currentSettings
        let notRead = keptSetup
        keptSetup = .kept(read)
        if case .notRead(let playing) = notRead, changed != playing {
            keep(read.applying(changesIn: changed, since: playing))
        } else {
            withoutSaving { apply(read) }
        }
    }

    /// Plays `settings`, a change made while the setup couldn't be read
    /// kept over what was, and saves it.
    private func keep(_ settings: SongSettings) {
        withoutSaving { apply(settings) }
        save(settings)
    }

    /// Notes whether anyone besides the person practicing practices here,
    /// each keeping their own setup of the song; no one when nobody is
    /// practicing, or the people can't be read.
    func readWhetherOthersPractice() {
        guard let person else {
            othersPractice = false
            return
        }
        do {
            othersPractice = try journal.people().contains { $0.id != person.id }
        } catch {
            // Unsaid: the line it decides is a note, and a failed read of
            // the people is said where the window reads them.
            othersPractice = false
        }
    }

    /// Whose setup of the song this is, and what it holds, said while
    /// others practice here: named, as a parent chosen as themselves may
    /// set a song up for a child. Nil while no one else practices here.
    var setupIsTheirs: String? {
        guard othersPractice, let practicing else { return nil }
        return "This is \(practicing.name)'s own setup of the song: "
            + "\(SongSettings.eachPersonsSetup). Everyone else who practices here keeps their own."
    }

    /// Makes `change` as what was kept, or what a step's set-up holds, is
    /// applied: never saved back, never the person's.
    func withoutSaving(_ change: () -> Void) {
        let applying = isApplyingSavedSettings
        isApplyingSavedSettings = true
        defer { isApplyingSavedSettings = applying }
        change()
    }

    /// Plays the song with `settings`, changing nothing kept.
    private func apply(_ settings: SongSettings) {
        mix = settings.apply(to: mix)
        speed = settings.speed
        if keptKey != nil { keptKey = settings.keyShift } else { keyShift = settings.keyShift }
        correctsTuning = settings.correctsTuning
        songClick.useSaved(settings.click)
    }

    /// Plays at full speed for this visit, as a setlist played through at
    /// full speed does, keeping the speed kept for the person: the one
    /// kept already, when the song starts again in the same run.
    func playAtFullSpeedForThisVisit() {
        guard speed != 1 else { return }
        isApplyingSavedSettings = true
        defer { isApplyingSavedSettings = false }
        if keptSpeed == nil { keptSpeed = speed }
        speed = 1
    }

    /// Back to the speed kept for the person as a full-speed run ends, so
    /// a change from here on is the person's own, and saved.
    func returnToSavedSpeed() {
        guard let saved = keptSpeed else { return }
        isApplyingSavedSettings = true
        defer { isApplyingSavedSettings = false }
        speed = saved
        keptSpeed = nil
    }

    /// Saves the setup half a second after the last change, so dragging a
    /// fader writes once, not on every step.
    func saveSettings() {
        guard !isApplyingSavedSettings else { return }
        pendingSave?.cancel()
        let settings = currentSettings
        pendingSave = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            save(settings)
        }
    }

    /// Saves a change still waiting for its half second, now: the person is
    /// leaving the song, or someone else is about to practice, and may come
    /// straight back to it.
    func saveNow() {
        guard pendingSave != nil else { return }
        pendingSave?.cancel()
        save(currentSettings)
    }

    /// Keeps `settings` as the person practicing's setup of the song. A
    /// save that fails names what changed since the last one kept:
    /// "speed". While their setup couldn't be read, the change is saved
    /// over it once it can be (``save(_:over:)``).
    private func save(_ settings: SongSettings) {
        pendingSave = nil
        guard let person else { return }
        let kept: SongSettings
        switch keptSetup {
        case .unread: return
        case .notRead(let playing): return save(settings, over: playing)
        case .kept(let setup): kept = setup
        }
        let changed = settings.changes(since: kept) ?? SongSettings.whatItKeeps
        let (journal, id) = (journal, song.id)
        let saved = problems.owned(by: practicing).attempt(
            .notSaved(changed, ofSong: song.name, subject: SetupOf(song: id))
        ) { try journal.setSongSettings(settings, of: id, for: person, at: .now) }
        if saved { keptSetup = .kept(settings) }
    }

    /// Saves `settings`, changed from `playing` while the person's setup
    /// couldn't be read, over what was saved, read first, as saving over
    /// what couldn't be read would erase it. One still unread is said at
    /// once ("Couldn't save your change to Harbor Road's speed: what was
    /// saved before couldn't be read…"), kept for Try Again, which reads
    /// it again, even once the song is left, and asked about by Quit. It
    /// is held as this player's: only its own next change stands in for
    /// it, as another window's save writes that window's changes alone,
    /// and a read of the setup in any window saves it first
    /// (``readSetup()``). Once saved, the song open in any window for the
    /// person reads it (``SetupSaved``).
    private func save(_ settings: SongSettings, over playing: SongSettings) {
        guard let person else { return }
        let changed = settings.changes(since: playing) ?? SongSettings.whatItKeeps
        let (journal, id, name) = (journal, song.id, song.name)
        problems.owned(by: practicing).attempt(
            .notSaved(changed, ofSong: name, subject: SetupOf(song: id), heldBy: playerID)
        ) { [weak self] in
            let saved: SongSettings
            do {
                saved = try journal.songSettings(of: id, for: person)
            } catch {
                throw LibraryProblems.NotReadToChange(
                    changed: "\(name)'s \(changed)", readError: error)
            }
            let kept = saved.applying(changesIn: settings, since: playing)
            try journal.setSongSettings(kept, of: id, for: person, at: .now)
            self?.saved(kept, over: settings)
            SetupSaved(song: id, person: person.id, setup: kept).post()
        }
    }

    /// `saved`, a change held while the setup couldn't be read, was saved
    /// by Try Again, from this window or another: the song, open for the
    /// person since its setup was read, reads it again, keeping any change
    /// made since its own last save over it, which it saves.
    func follow(_ saved: SetupSaved) {
        guard saved.song == song.id, saved.person == person?.id,
            case .kept(let kept) = keptSetup, kept != saved.setup
        else { return }
        keptSetup = .notRead(playing: kept)
        readSetup()
    }

    /// The setup is read and saved again, `kept`, with the change
    /// `settings` over it: played, with any change made since kept over
    /// it too, which a save on its way saves.
    private func saved(_ kept: SongSettings, over settings: SongSettings) {
        guard case .notRead = keptSetup else { return }
        keptSetup = .kept(kept)
        let playing = kept.applying(changesIn: currentSettings, since: settings)
        withoutSaving { apply(playing) }
    }

    /// Keeps the click's bar as the song's, for everyone who plays it, at
    /// once: a waltz is a waltz whoever plays it. The library, read again,
    /// gives every window's player the same.
    func keepBar() {
        let kept = bar.kept
        guard kept != song.facts.bar else { return }
        song = song.setting(\.bar, to: kept)
        let (journal, id) = (journal, song.id)
        problems.attempt(.notSaved("\(song.name)'s bar for the click")) {
            try journal.setBar(kept, ofSong: id)
            NotificationCenter.default.post(name: .libraryChanged, object: nil)
        }
    }

    /// The click plays the song's bar, as kept: one another window chose.
    func followBar() {
        bar.adopt(song.facts.bar)
    }
}

/// What a save of a person's setup of a song sets, for a later save of it
/// to stand in for one that failed.
private struct SetupOf: Hashable {
    let song: SongID
}

/// A person's setup of a song saved by Try Again, which every window's
/// player of it hears (``PlayerModel/follow(_:)``).
struct SetupSaved {
    static let name = Notification.Name("PracticeKitSongSetupSaved")

    let song: SongID
    let person: UUID
    let setup: SongSettings

    /// Tells every window.
    func post() {
        NotificationCenter.default.post(name: Self.name, object: self)
    }
}
