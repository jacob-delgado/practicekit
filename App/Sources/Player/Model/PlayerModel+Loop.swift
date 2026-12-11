import Accessibility
import AudioEngine
import Foundation

/// Setting, nudging and clearing the A-B loop, and handing it to the audio
/// thread.
extension PlayerModel {
    func setLoopStart() {
        loopMarker.markStart(at: positionSeconds)
        applyLoop()
        announceLoop()
    }

    /// Ends the loop where playback is and goes back to its start, so the
    /// passage plays again at once (the end itself is outside the loop, and
    /// playback would otherwise run on past it).
    func setLoopEnd() {
        guard let start = loopMarker.markEnd(at: positionSeconds) else { return }
        applyLoop()
        seek(toSeconds: start)
        announceLoop()
    }

    /// The loop's range, as the line under the waveform says it:
    /// "Loop 0:32.0–0:40.5".
    static func loopRange(_ loop: ClosedRange<Double>) -> String {
        "Loop \(WaveformView.preciseClock(loop.lowerBound))–\(WaveformView.preciseClock(loop.upperBound))"
    }

    /// Where [ marked the loop's start, and how to end it.
    static func loopStartMarked(at start: Double) -> String {
        "Loop starts at \(WaveformView.preciseClock(start)). Press ] where it ends."
    }

    /// Says what [ or ] set, as the line under the waveform now shows it:
    /// a key pressed while playing moves no focus, so VoiceOver would
    /// hear nothing of it.
    private func announceLoop() {
        let said = loop.map(Self.loopRange) ?? loopMarker.markedStart.map(Self.loopStartMarked)
        if let said { AccessibilityNotification.Announcement(said).post() }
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
        applyLoopRest()
        player.loop = range.map {
            Int($0.lowerBound * player.sampleRate)..<Int($0.upperBound * player.sampleRate)
        }
    }

    /// Settings for every song's loop, in the Playback menu.
    enum LoopSetting {
        /// Whether Play at a loop's start begins a bar before it.
        static let leadIn = "loopLeadInBar"
        /// Seconds of rest after each pass of the loop.
        static let rest = "loopRestSeconds"
    }

    /// A bar of the song: from its tempo and time signature, or two seconds
    /// when the tempo isn't known.
    var barSeconds: Double {
        song.info.tempoBPM.map { 60 / $0 * Double(beatsPerBar) } ?? 2
    }

    /// With the lead-in on, Play from anywhere in the loop starts the loop
    /// again a bar early, so the person can come in on time. Play from
    /// outside the loop starts where they chose.
    func leadIntoLoop() {
        guard UserDefaults.standard.bool(forKey: LoopSetting.leadIn), let loop,
            loop.contains(positionSeconds)
        else { return }
        seekForPlay(toSeconds: max(0, loop.lowerBound - barSeconds))
    }

    /// Hands the rest between passes to the audio thread: seconds of real
    /// time, so in song frames at the current speed.
    func applyLoopRest() {
        guard let player else { return }
        let seconds = UserDefaults.standard.double(forKey: LoopSetting.rest)
        player.loopRest = Int(seconds * player.sampleRate * speed)
    }
}
