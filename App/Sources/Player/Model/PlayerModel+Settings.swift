import Audio
import AudioEngine
import Foundation
import Library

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
    /// to come back to.
    func applySavedSettings() throws(SongFile.Failure) {
        isApplyingSavedSettings = true
        defer { isApplyingSavedSettings = false }
        let storedGain = stems.storedGain
        if mix.storedGain != storedGain { mix.storedGain = storedGain }
        let saved = try SongSettings.load(from: song.folder)
        pendingSave?.cancel()
        pendingSave = nil
        mix = saved.apply(to: mix)
        speed = saved.speed
        if keptKey != nil { keptKey = saved.keyShift } else { keyShift = saved.keyShift }
        correctsTuning = saved.correctsTuning
        songClick.useSaved(saved.click)
        bar = ClickBar(beats: saved.beatsPerBar, accentOffset: saved.accentOffset)
        keptSettings = currentSettings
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
            ifUnread: .lastsUntilLeft
        ) { [weak self] in
            let latest = self.flatMap { $0.song.folder == folder ? $0.currentSettings : nil }
            let saving = latest ?? settings
            try saving.save(to: folder)
            self?.keptSettings = saving
        }
    }
}
