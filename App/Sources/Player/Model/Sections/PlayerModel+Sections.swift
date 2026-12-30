import Analysis
import Audio
import Coaching
import Foundation
import Journal
import Library
import Practice
import PracticeVocabulary

/// Moving between a song's sections, saving the loop as one, and editing
/// them: names, confirming suggestions, removing, and the rig each one
/// plays with.
extension PlayerModel {
    /// The song's named parts; none while they weren't read.
    var sections: SongSections { sectionLane.sections }

    /// Jumps to the next band after the section playing, or the previous
    /// one (the start of the one playing once it has played a second),
    /// band by band across the strip's rows in song order, so every band
    /// is reached, two starting together too
    /// (``SongSections/section(after:at:)``).
    func jumpToSection(forward: Bool) {
        let (now, current) = (positionSeconds, place.section)
        let target =
            forward
            ? sections.section(after: current, at: now) : sections.section(before: current, at: now)
        if let target { jump(to: target) }
    }

    /// Saves the loop as a section called `name`: the same part as a
    /// suggestion confirms it, and a suggestion it reaches under a bar
    /// into meets its edge (``SongSections/save(_:leeway:)``).
    func saveLoop(as name: String) {
        guard let loop else { return }
        let bar = barSeconds(over: loop)
        sectionLane.change(leeway: bar) {
            $0.save(
                SongSection(name: name, start: loop.lowerBound, end: loop.upperBound), leeway: bar)
        }
    }

    /// Jumps to the start of `section`, the section playing while the
    /// song is in it, as a band clicked or stepped to is, though another
    /// starts there too (``SongPlace/choose(_:)``).
    func jump(to section: SongSection) {
        seek(toSeconds: section.start)
        place.choose(section.id)
    }

    /// Loops `section` from its start.
    func loop(_ section: SongSection) {
        setLoop(section.range)
        seek(toSeconds: section.start)
    }

    func rename(_ section: SongSection, to name: String) {
        var renamed = section
        renamed.name = name
        renamed.isConfirmed = true
        sectionLane.change(leeway: barSeconds(over: section.range)) { $0.update(renamed) }
    }

    /// The person says a suggested section is right.
    func confirm(_ section: SongSection) {
        var confirmed = section
        confirmed.isConfirmed = true
        sectionLane.change(leeway: barSeconds(over: section.range)) { $0.update(confirmed) }
    }

    func remove(_ section: SongSection) {
        sectionLane.change(leeway: barSeconds(over: section.range)) { $0.remove(section.id) }
    }

    /// Plays `section` with the rig in `slot`, or with whatever rig is on
    /// when nil.
    func setRig(_ slot: RigSlot?, for section: SongSection) {
        sectionLane.setRig(slot, of: section.id)
    }

    /// The rig `section` plays with, nil for whatever rig is on.
    func rigSlot(of section: SongSection) -> RigSlot? {
        sectionLane.rigs.slot(of: section.id)
    }

    /// Whether any section plays a rig of its own.
    var anySectionRig: Bool { sectionLane.rigs.anyRig(in: sections) }

    /// Whether the rig follows the song's sections or a footswitch.
    var rigSwitching: SectionRigs.RigSwitching {
        get { sectionLane.rigs.rigSwitching }
        set { sectionLane.setRigSwitching(newValue) }
    }

    /// What of the song a run covers with the loop as it is: the whole
    /// song with none; a part's loop, the part; a section another loop
    /// spans to within a bar past each edge; or a plain loop's passage,
    /// the same passage while each edge moves less than a bar.
    var loopCovers: PlayedStretch {
        guard let loop else { return .wholeSong }
        let bar = barSeconds(over: loop)
        return loopMarker.sectionLooped(in: sections, leeway: bar).map {
            .section(id: $0.id, name: $0.name, loop: loop)
        } ?? .loop(LoopedPassage(seconds: loop, leeway: bar))
    }

    /// Notes the song playing on from `start` to `end` over the loop as it
    /// is, at its tempo, with its guitar part and in its key as they are
    /// now; not a jump, back by a loop's end or a seek, or along by a seek.
    func notePlayed(from start: Double, to end: Double) {
        guard isPlaying, end > start, end - start < 1 else { return }
        if playedSinceRun == nil {
            playedSinceRun = PlayedSinceLastRun(songSeconds: durationSeconds, leeway: barSeconds)
        }
        playedSinceRun?.played(
            from: start, to: end, over: loopCovers,
            sounding: PlayedSound(
                tempoBPM: playingTempoBPM, guitarHeard: !guitarIsLeftOutAlone, keyShift: keyShift,
                bandsKey: bandsKey))
    }

    /// The rig the section playing calls for, when rigs follow sections:
    /// kept in ``place``, so a reader is told as the section changes, not
    /// as the position moves.
    var sectionRigSlot: RigSlot? { place.sectionRig }

    /// The next section, starting within ten seconds of playing (at this
    /// speed), that switches the rig away from `current`, the Play
    /// window's slot.
    func upcomingRig(current: Int) -> (section: String, slot: RigSlot)? {
        guard isPlaying,
            let next = sectionLane.rigs.nextRigChange(
                in: sections, after: positionSeconds, within: 10 * max(speed, 0.1),
                from: RigSlot(rawValue: current))
        else { return nil }
        return (next.section.name, next.slot)
    }
}

extension PlayerModel: StepPlayer {
    var playing: HowPlayed { HowPlayed(showing: self) }

    func takePlayed() -> PlayedSinceLastRun? {
        defer { playedSinceRun = nil }
        return playedSinceRun
    }

    func forgetPlayed() { playedSinceRun = nil }

    var isCountingIn: Bool { player?.isCountingIn == true }

    var songID: SongID { song.id }

    func partLoop(over part: SongFocus.Part) -> PartLoop {
        PartLoop(
            over: part, barBefore: barLengths.seconds(before: part.seconds.lowerBound),
            barAfter: barLengths.seconds(after: part.seconds.upperBound),
            songSeconds: durationSeconds)
    }

    var songParts: [SongFocus.Part] {
        SongFocus.Part.numbered(
            sections.all.filter(\.isConfirmed).map {
                SongFocus.Part(id: $0.id, name: $0.name, seconds: $0.range)
            })
    }

    var songSections: SongSections {
        let names = Dictionary(
            songParts.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        return SongSections(
            sections.all.map { section in
                var named = section
                named.name = names[section.id] ?? section.name
                return named
            })
    }
}

extension HowPlayed {
    /// How `player`'s song is playing: its tempo, its full speed, its
    /// guitar part and what of it the loop covers.
    @MainActor init(showing player: PlayerModel) {
        self.init(
            tempoBPM: player.playingTempoBPM,
            fullSpeedBPM: player.song.tempo.fullSpeedBPM,
            tempoCertainty: player.tempoCertainty,
            guitar: player.guitarIsLeftOutAlone ? .silent : .heard, keyShift: player.keyShift,
            bandsKey: player.bandsKey,
            covering: player.loopCovers,
            wholeRunSeconds: player.durationSeconds > 0 && player.speed > 0
                ? player.durationSeconds / player.speed : nil,
            songSeconds: player.durationSeconds > 0 ? player.durationSeconds : nil)
    }
}
