import Audio
import AudioEngine
import Foundation
import Library
import PracticeVocabulary

/// Keeping the song's setup (mix, speed, key, tuning, click) beside it in
/// practice.json (#29), so it reopens as the person left it.
extension PlayerModel {
    /// The setup as it is now, to save.
    var currentSettings: SongSettings {
        SongSettings(
            mix: mix, speed: keptSpeed ?? speed, keyShift: keptKey ?? keyShift,
            correctsTuning: correctsTuning,
            click: songClick.setting, beatsPerBar: bar.beats, accentOffset: bar.accentOffset)
    }

    /// Applies the mix, speed and key saved beside the song, if any,
    /// replacing a change still waiting to be saved. The stems' stored gain
    /// is applied first: a song whose setup can't be read plays at the level
    /// of one never set up, and a read that fails again changes nothing.
    /// While a session's step holds Key for a test, the saved Key is kept
    /// to come back to. A setup whose save failed as the song was open
    /// before plays over it as the song loads (``playSettingsWaiting()``).
    func applySavedSettings() throws(SongFile.Failure) {
        isApplyingSavedSettings = true
        defer { isApplyingSavedSettings = false }
        let storedGain = stems.gainToUndo
        if mix.storedGain != storedGain { mix.storedGain = storedGain }
        let saved = try SongSettings.load(from: song.folder)
        pendingSave?.cancel()
        pendingSave = nil
        apply(saved)
        keptSettings = currentSettings
    }

    /// Plays, as the song loads, the setup whose save failed as it was
    /// open before, over the one read or in place of one damaged, as the
    /// notice says what wasn't saved is kept while PracticeKit is open;
    /// then saves it again: kept, if it saves now; said again, "Still",
    /// if it doesn't. Not while the song's setup couldn't be read, whose
    /// failure stays said: the song never writes over what it couldn't
    /// read. Never as the model is made, which a window does on each
    /// redraw: reading the notice there redraws the window as it changes.
    func playSettingsWaiting() {
        let folder = song.folder
        reads.playWaitingChange(to: SongSettings.url(in: folder)) { (waiting: SongSettings) in
            withoutSaving { apply(waiting) }
            let shown = currentSettings
            return (shown, saving(shown, to: folder))
        }
    }

    /// Makes `change` as what was saved, or what a step's set-up holds,
    /// is applied: never saved back, never the person's.
    func withoutSaving(_ change: () -> Void) {
        let applying = isApplyingSavedSettings
        isApplyingSavedSettings = true
        defer { isApplyingSavedSettings = applying }
        change()
    }

    /// Plays the song with `settings`, changing nothing saved.
    private func apply(_ settings: SongSettings) {
        mix = settings.apply(to: mix)
        speed = settings.speed
        if keptKey != nil { keptKey = settings.keyShift } else { keyShift = settings.keyShift }
        correctsTuning = settings.correctsTuning
        songClick.useSaved(settings.click)
        bar = ClickBar(beats: settings.beatsPerBar, accentOffset: settings.accentOffset)
    }

    /// Plays at full speed for this visit, as a setlist played through at
    /// full speed does, keeping the speed saved beside the song: the one
    /// kept already, when the song starts again in the same run.
    func playAtFullSpeedForThisVisit() {
        guard speed != 1 else { return }
        isApplyingSavedSettings = true
        defer { isApplyingSavedSettings = false }
        if keptSpeed == nil { keptSpeed = speed }
        speed = 1
    }

    /// Back to the speed saved beside the song as a full-speed run ends,
    /// so a change from here on is the person's own, and saved.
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
        let folder = song.folder
        pendingSave = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            save(settings, to: folder)
        }
    }

    /// Saves a change still waiting for its half second, now: the person is
    /// leaving the song and may come straight back to it.
    func saveNow() {
        guard pendingSave != nil else { return }
        pendingSave?.cancel()
        pendingSave = nil
        save(currentSettings, to: song.folder)
    }

    /// Saves `settings`, unless the song's setup couldn't be read: then
    /// the change plays until the person leaves the song. A save that
    /// fails names what changed since the last one kept: "speed". Tried
    /// again, it saves the setup as it is by then, while the song is open,
    /// never an older one over a change made since.
    private func save(_ settings: SongSettings, to folder: URL) {
        let changed = settings.changes(since: keptSettings) ?? SongSettings.whatItKeeps
        reads.save(
            changed, ofSong: song.name, file: SongSettings.url(in: folder),
            ifUnread: .lastsUntilLeft, keeping: settings, saving(settings, to: folder))
    }

    /// The work that saves `settings` in `folder`, or the setup as it is
    /// by then while the song is open here, noting what the file holds.
    private func saving(
        _ settings: SongSettings, to folder: URL
    ) -> @MainActor () throws -> Void {
        { [weak self] in
            let open = self.flatMap { $0.song.folder == folder ? $0 : nil }
            let saving = open?.currentSettings ?? settings
            try saving.save(to: folder)
            open?.keptSettings = saving
        }
    }
}
