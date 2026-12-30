import Accessibility
import AudioEngine
import Foundation
import Practice

/// Setting, nudging and clearing the A-B loop, and handing it to the audio
/// thread.
extension PlayerModel {
    func setLoopStart() {
        loopEndRefusal = nil
        loopMarker.markStart(at: positionSeconds)
        announceLoop(after: applyLoop())
    }

    /// Ends the loop where playback is and goes back to its start, so the
    /// passage plays again at once (the end itself is outside the loop, and
    /// playback would otherwise run on past it). An end not after the
    /// start is said, shown and aloud, as a key moves no focus.
    func setLoopEnd() {
        do {
            try loopMarker.markEnd(at: positionSeconds)
            loopEndRefusal = nil
            announceLoop(after: applyLoop(.goesToItsStart))
        } catch {
            loopEndRefusal = error
            AccessibilityNotification.Announcement(Self.loopEndRefusedAloud(error)).post()
        }
    }

    /// Why ] made no loop, and what to do: "The end has to come after
    /// 0:32.0. Play past it, then press ]."
    static func loopEndRefused(_ refusal: LoopMarker.EndNotAfterStart) -> String {
        "The end has to come after \(WaveformView.preciseClock(refusal.start)). Play past it, then press ]."
    }

    /// ``loopEndRefused(_:)`` as VoiceOver says it, the time and the key
    /// in words.
    private static func loopEndRefusedAloud(_ refusal: LoopMarker.EndNotAfterStart) -> String {
        "The end has to come after \(WaveformView.spokenTime(refusal.start)). "
            + "Play past it, then press the right bracket key."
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

    /// Says what [ or ] set, as the line under the waveform now shows it,
    /// the times and the key in words: a key pressed while playing moves
    /// no focus, so VoiceOver would hear nothing of it, and it reads
    /// "0:32.0" and "]" out mark by mark. After `takeSaid`, what the
    /// change did to a take, in one announcement: a second would cut the
    /// first off.
    private func announceLoop(after takeSaid: String?) {
        let loopSaid =
            loop.map(Self.loopRangeAloud) ?? loopMarker.markedStart.map(Self.loopStartMarkedAloud)
        let said = [takeSaid, loopSaid].compactMap(\.self).joined(separator: " ")
        if !said.isEmpty { AccessibilityNotification.Announcement(said).post() }
    }

    /// A take ended by a change of the loop, which a key makes with focus
    /// elsewhere: the Record button changes without a word.
    private static let takeKeptAsTheLoopChanged =
        "Recording stopped as the loop changed. Your take is kept."

    /// Hands the loop to the audio thread (``applyLoop(_:)``), the song
    /// going where `song` says, saying to VoiceOver a take it ended.
    private func applyLoopAloud(_ song: AsTheLoopChanges = .staysWhereItIs) {
        if let takeSaid = applyLoop(song) {
            AccessibilityNotification.Announcement(takeSaid).post()
        }
    }

    /// "Loop from 32 seconds to 40.5 seconds."
    private static func loopRangeAloud(_ loop: ClosedRange<Double>) -> String {
        "Loop from \(WaveformView.spokenTime(loop.lowerBound)) to "
            + "\(WaveformView.spokenTime(loop.upperBound))."
    }

    /// "Loop starts at 32 seconds. Press the right bracket key where it
    /// ends."
    private static func loopStartMarkedAloud(at start: Double) -> String {
        "Loop starts at \(WaveformView.spokenTime(start)). Press the right bracket key where it ends."
    }

    /// Moves the loop's start or end one step: a beat when the song's
    /// tempo is known, otherwise a quarter second.
    func nudgeLoop(_ edge: LoopMarker.Edge, later: Bool) {
        let step = song.tempo.bpm.map { 60 / $0 } ?? 0.25
        loopEndRefusal = nil
        loopMarker.nudge(edge, by: later ? step : -step, songLength: durationSeconds)
        applyLoopAloud()
    }

    /// Loops `range`, or with nil, stops looping and clears a start marked.
    func setLoop(_ range: ClosedRange<Double>?) {
        loopEndRefusal = nil
        loopMarker.set(range)
        applyLoopAloud()
    }

    /// Loops `part` as ``PartLoop`` does, from a bar before it where there
    /// is one to a bar after, as the part's loop: the part is the section
    /// playing all through it and the one its runs are played over, until
    /// the loop changes (``LoopMarker/loopingPart(_:part:)``). Goes to the
    /// loop's start, as a section's Loop does, so the strip names the part
    /// and Play plays it at once, not from where the song was left. With
    /// nil, stops looping. Every part's loop is set here.
    func loop(_ part: SongFocus.Part?) {
        guard let part else { return setLoop(nil) }
        let range = partLoop(over: part).seconds
        loopEndRefusal = nil
        loopMarker =
            sections.all.first { $0.id == part.id }
            .map { .loopingPart(range, part: $0.id) } ?? .looping(range)
        applyLoopAloud(.goesToItsStart)
    }

    /// Where the song goes as the loop is handed over (``applyLoop(_:)``).
    private enum AsTheLoopChanges {
        /// It plays on where it is.
        case staysWhereItIs
        /// It goes to the loop's start, as ] and a part's Loop do.
        case goesToItsStart
    }

    /// Hands the loop to the audio thread, in frames, the song going where
    /// `song` says: a take being recorded ends where the loop changes,
    /// and is kept (``SongPlayback/loopChanged()``), before the loop is
    /// handed over, as a move ends it before the song moves. In the
    /// count-in, the song counts in again, once: to the new loop's start
    /// where it goes there or counted in to the old one's, else from
    /// where it stands (``PracticePlayer/frameCountedInTo(onceTheLoopIs:)``),
    /// the run's take recorded on (``SongPlayback/loopChangedCountingIn()``).
    /// Returns what to tell VoiceOver of a take it ended, if it did.
    @discardableResult
    private func applyLoop(_ song: AsTheLoopChanges = .staysWhereItIs) -> String? {
        let range = loop
        guard let player else { return nil }
        applyLoopRest()
        let frames = range.map {
            player.playable(
                Int($0.lowerBound * player.sampleRate)..<Int($0.upperBound * player.sampleRate))
        }
        guard frames != player.loop else {
            goToTheLoopsStart(if: song)
            return nil
        }
        guard let countedInTo = player.frameCountedInTo(onceTheLoopIs: frames) else {
            let kept = changePlayback({ $0.loopChanged() }) == .takeEnds && keepTake(from: player)
            player.loop = frames
            goToTheLoopsStart(if: song)
            return kept ? Self.takeKeptAsTheLoopChanged : nil
        }
        player.loop = frames
        // A take ended in the count-in began in it, and holds none of the
        // song to keep. Counted in once, not again by a seek to the start:
        // each count-in hands the run's input a new capture.
        let start = song == .goesToItsStart ? frames?.lowerBound : nil
        countInAgain(
            fromFrame: start ?? countedInTo, on: player,
            after: changePlayback { $0.loopChangedCountingIn() })
        return nil
    }

    /// Goes to the loop's start where `song` says the song goes there.
    private func goToTheLoopsStart(if song: AsTheLoopChanges) {
        guard song == .goesToItsStart, let start = loop?.lowerBound else { return }
        seek(toSeconds: start)
    }

    /// A bar of the song: from its tempo and time signature, or two seconds
    /// when the tempo isn't known.
    var barSeconds: Double {
        song.tempo.bpm.map { 60 / $0 * Double(beatsPerBar) } ?? 2
    }

    /// A bar of the song over `range`: ``barSeconds``, measured by the
    /// beats found there against the whole song's (``BarLengths``), so
    /// "within a bar" holds where the band slows down or speeds up.
    func barSeconds(over range: ClosedRange<Double>) -> Double {
        barLengths.seconds(over: range)
    }

    /// Has ``place`` follow the loop, with a bar where it lies as the
    /// leeway past a section's edges that is still that section's.
    func followLoop() {
        place.follow(loopMarker, leeway: loopMarker.range.map(barSeconds(over:)) ?? barSeconds)
    }

    /// How long the song's bars last where in it, by the beats found.
    var barLengths: BarLengths {
        BarLengths(songBarSeconds: barSeconds, beats: beatTimes)
    }

    /// Where Play from `seconds` starts instead: with the lead-in on, from
    /// anywhere in the loop, the loop again a bar early, so the person can
    /// come in on time; nil from outside the loop, which starts where they
    /// chose.
    func leadIntoLoop(from seconds: Double) -> Double? {
        guard preferences.loopLeadInBar, let loop,
            loop.contains(seconds)
        else { return nil }
        return max(0, loop.lowerBound - barLengths.seconds(before: loop.lowerBound))
    }

    /// Hands the rest between passes to the audio thread: seconds of real
    /// time, so in song frames at the current speed.
    func applyLoopRest() {
        guard let player else { return }
        let seconds = preferences.loopRestSeconds
        player.loopRest = Int(seconds * player.sampleRate * speed)
    }
}
