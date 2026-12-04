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
            // A setup that cannot be saved is only not remembered; playing is
            // unaffected, so there is nothing to show.
            try? settings.save(to: folder)
        }
    }

    /// Saves a change still waiting for its half second, now: the person is
    /// leaving the song and may come straight back to it.
    func saveNow() {
        guard pendingSave != nil else { return }
        pendingSave?.cancel()
        pendingSave = nil
        try? currentSettings.save(to: song.folder)
    }
}
