import AudioEngine
import Foundation

/// Setting, nudging and clearing the A-B loop, and handing it to the audio
/// thread.
extension PlayerModel {
    func setLoopStart() {
        loopMarker.markStart(at: positionSeconds)
        applyLoop()
    }

    /// Ends the loop where playback is and goes back to its start, so the
    /// passage plays again at once (the end itself is outside the loop, and
    /// playback would otherwise run on past it).
    func setLoopEnd() {
        guard let start = loopMarker.markEnd(at: positionSeconds) else { return }
        applyLoop()
        seek(toSeconds: start)
    }

    /// Moves the loop's start or end one step: a beat when the song's
    /// tempo is known, otherwise a quarter second.
    func nudgeLoop(_ edge: LoopMarker.Edge, later: Bool) {
        let step = song.info.tempoBPM.map { 60 / $0 } ?? 0.25
        loopMarker.nudge(edge, by: later ? step : -step, songLength: durationSeconds)
        applyLoop()
    }

    func setLoop(_ range: ClosedRange<Double>?) {
        loopMarker.set(range)
        applyLoop()
    }

    /// Hands the loop to the audio thread, in frames.
    private func applyLoop() {
        let range = loop
        guard let player else { return }
        player.loop = range.map {
            Int($0.lowerBound * player.sampleRate)..<Int($0.upperBound * player.sampleRate)
        }
    }
}
