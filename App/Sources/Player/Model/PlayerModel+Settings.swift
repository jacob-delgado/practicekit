import AudioEngine
import Foundation

/// Keeping the song's setup (mix, speed, key, tuning, click) beside it in
/// practice.json (#29), so it reopens as the person left it.
extension PlayerModel {
    /// The setup as it is now, to save.
    var currentSettings: SongSettings {
        SongSettings(
            mix: mix, speed: speed, keyShift: keyShift, correctsTuning: correctsTuning,
            clickVolume: clickVolume, beatsPerBar: beatsPerBar)
    }

    /// Saves the setup half a second after the last change, so dragging a
    /// fader writes once, not on every step.
    func saveSettings() {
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

    private func save(_ settings: SongSettings, to folder: URL) {
        problems.attempt(.notSaved("the song's mix and speed", of: folder)) {
            try settings.save(to: folder)
        }
    }
}
