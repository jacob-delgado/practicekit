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
    /// unread until the song loads, and while its read failed, when no
    /// change is saved over what couldn't be read.
    enum KeptSetup: Equatable {
        case unread
        case kept(SongSettings)
    }

    /// The setup as it is now, to save.
    var currentSettings: SongSettings {
        SongSettings(
            mix: mix, speed: keptSpeed ?? speed, keyShift: keptKey ?? keyShift,
            correctsTuning: correctsTuning, click: songClick.setting)
    }

    /// Reads the person practicing's setup of the song from the journal and
    /// plays it, replacing a change still waiting to be saved. The stems'
    /// stored gain is applied first: a song whose setup can't be read
    /// plays at the level of one never set up. While a session's step
    /// holds Key for a test, the Key kept is kept to come back to. A read
    /// that fails is said, with Try Again, which reads it again; until
    /// then the song plays as it is, and a change lasts until the person
    /// leaves it. With nobody practicing, the song plays as recorded.
    func readSetup() {
        let storedGain = stems.gainToUndo
        if mix.storedGain != storedGain { mix.storedGain = storedGain }
        guard let person else { return }
        let (journal, id) = (journal, song.id)
        let readAgain: @MainActor () -> Void = { [weak self] in self?.readSetup() }
        let read = problems.owned(by: practicing).read(
            .notRead("\(song.name)'s \(SongSettings.whatItKeeps)"), readAgain: readAgain
        ) { try journal.songSettings(of: id, for: person) }
        guard let read else { return }
        pendingSave?.cancel()
        pendingSave = nil
        withoutSaving { apply(read) }
        keptSetup = .kept(read)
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

    /// Keeps `settings` as the person practicing's setup of the song,
    /// unless their setup couldn't be read: then the change plays until
    /// they leave the song, as saving it would erase what the journal
    /// keeps. A save that fails names what changed since the last one
    /// kept: "speed".
    private func save(_ settings: SongSettings) {
        pendingSave = nil
        guard let person, case .kept(let kept) = keptSetup else { return }
        let changed = settings.changes(since: kept) ?? SongSettings.whatItKeeps
        let (journal, id) = (journal, song.id)
        let saved = problems.owned(by: practicing).attempt(
            .notSaved(changed, ofSong: song.name, subject: SetupOf(song: id))
        ) { try journal.setSongSettings(settings, of: id, for: person, at: .now) }
        if saved { keptSetup = .kept(settings) }
    }

    /// Keeps the click's bar as the song's, for everyone who plays it, at
    /// once: a waltz is a waltz whoever plays it. The library, read again,
    /// gives every window's player the same.
    func keepBar() {
        let kept = SongBar(beats: bar.beats, accentOffset: bar.accentOffset)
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
        let kept = ClickBar(beats: song.facts.bar.beats, accentOffset: song.facts.bar.accentOffset)
        if bar != kept { bar = kept }
    }
}

/// What a save of a person's setup of a song sets, for a later save of it
/// to stand in for one that failed.
private struct SetupOf: Hashable {
    let song: SongID
}
