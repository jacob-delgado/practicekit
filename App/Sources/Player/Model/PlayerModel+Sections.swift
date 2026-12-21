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
    var sections: SongSections { keptSections.value ?? SongSections() }

    /// Jumps to the next section after the play position, or the previous
    /// one (the start of the one playing when it has played a moment).
    func jumpToSection(forward: Bool) {
        let now = positionSeconds
        let target =
            forward
            ? sections.all.first { $0.start > now + 0.01 }
            : sections.all.last { $0.start < now - 1 }
        if let target { jump(to: target) }
    }

    /// Saves the loop as a section called `name`.
    func saveLoop(as name: String) {
        guard let loop else { return }
        changeSections {
            $0.add(SongSection(name: name, start: loop.lowerBound, end: loop.upperBound))
        }
    }

    /// Jumps to the start of `section`.
    func jump(to section: SongSection) {
        seek(toSeconds: section.start)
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
        changeSections { $0.update(renamed) }
    }

    /// The person says a suggested section is right.
    func confirm(_ section: SongSection) {
        var confirmed = section
        confirmed.isConfirmed = true
        changeSections { $0.update(confirmed) }
    }

    func remove(_ section: SongSection) {
        changeSections { $0.remove(section.id) }
    }

    /// Plays `section` with the rig in `slot` (0 for A to 3 for D), or with
    /// whatever rig is on when nil.
    func setRig(_ slot: Int?, for section: SongSection) {
        changeRigs { $0.setSlot(slot, of: section.id) }
    }

    /// The rig `section` plays with, nil for whatever rig is on.
    func rigSlot(of section: SongSection) -> Int? {
        rigs.slot(of: section.id)
    }

    /// Whether any section plays a rig of its own.
    var anySectionRig: Bool { rigs.anyRig(in: sections) }

    /// Whether the rig follows the song's sections or a footswitch.
    var rigSwitching: SectionRigs.RigSwitching {
        get { rigs.rigSwitching }
        set { changeRigs { $0.rigSwitching = newValue } }
    }

    /// What of the song a run covers with the loop as it is: the whole
    /// song with none; a part's loop, the part; a section another loop
    /// spans to within a bar past each edge; or a plain loop's passage,
    /// the same passage while each edge moves less than a bar.
    var loopCovers: PlayedStretch {
        guard let loop else { return .wholeSong }
        return loopMarker.sectionLooped(in: sections, leeway: barSeconds).map {
            .section(id: $0.id, name: $0.name, loop: loop)
        } ?? .loop(LoopedPassage(seconds: loop, leeway: barSeconds))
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

    /// The rig the section playing calls for, when rigs follow sections.
    var sectionRigSlot: Int? { rigs.slot(at: positionSeconds, in: sections) }

    /// The next section, starting within ten seconds of playing (at this
    /// speed), that switches the rig away from `current`.
    func upcomingRig(current: Int) -> (section: String, slot: Int)? {
        guard isPlaying,
            let next = rigs.nextRigChange(
                in: sections, after: positionSeconds, within: 10 * max(speed, 0.1), from: current)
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

    var songID: SongID { song.id }

    func partLoop(over part: SongFocus.Part) -> PartLoop {
        PartLoop(over: part, barSeconds: barSeconds, songSeconds: durationSeconds)
    }

    var songParts: [SongFocus.Part] {
        SongFocus.Part.numbered(
            sections.all.filter(\.isConfirmed).map {
                SongFocus.Part(id: $0.id, name: $0.name, seconds: $0.range)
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

/// The song's sections, kept by the journal for everyone: suggested as
/// it loads, and changed in place; and the rigs they play, kept beside
/// the song.
extension PlayerModel {
    /// Reads the song's sections from the journal; whether it could.
    @discardableResult
    func readSections() -> Bool {
        let (journal, id) = (journal, song.id)
        return problems.attempt(.notRead("\(song.name)'s sections")) { [weak self] in
            self?.keptSections = .read(try journal.sections(of: id))
        }
    }

    /// A song whose sections were never found gets suggested ones,
    /// unconfirmed ("Chorus?", dashed) until the person confirms or edits
    /// them, found once, as it first opens: a person who removed every one
    /// keeps none. One found that the person has, or had and removed,
    /// keeps its identity and their name
    /// (``Journal/keepFoundSections(_:of:leeway:at:)``).
    func suggestSections(from stems: [Stem: AudioSamples]) async {
        guard keptSections.isRead, !sectionsWereFound() else { return }
        let suggestions = await Task.detached(priority: .utility) {
            SectionFinder.suggest(
                harmony: [stems[.bass], stems[.other]].compactMap { $0 },
                layers: Stem.allCases.compactMap { stems[$0] })
        }.value
        let found = suggestions.map {
            SongSection(name: $0.name, start: $0.start, end: $0.end, isConfirmed: false)
        }
        let (journal, id, leeway) = (journal, song.id, barSeconds)
        problems.attempt(.notSaved("\(song.name)'s sections")) {
            try journal.keepFoundSections(found, of: id, leeway: leeway)
        }
        readSections()
    }

    /// Whether the song's sections were ever found, or that couldn't be
    /// read: then none are found over them.
    private func sectionsWereFound() -> Bool {
        var found = true
        problems.attempt(.notRead("\(song.name)'s sections")) { [journal, id = song.id] in
            found = try journal.sectionsWereFound(of: id)
        }
        return found
    }

    /// Changes the sections, and keeps them in the journal for everyone;
    /// not until they are read, as keeping the rest would remove them.
    func changeSections(_ change: (inout SongSections) -> Void) {
        if !keptSections.isRead { readSections() }
        let sections: SongSections
        do {
            sections = try keptSections.change(change)
        } catch {
            // Unread: the read that failed is said in the window's notice,
            // with Try Again, and nothing is kept over the journal's.
            return
        }
        let (journal, id) = (journal, song.id)
        problems.attempt(.notSaved("\(song.name)'s sections")) {
            try journal.setSections(sections, of: id)
        }
    }

    /// Changes the rigs the sections play and saves them beside the song;
    /// not while they couldn't be read, as saving would erase them.
    func changeRigs(_ change: (inout SectionRigs) -> Void) {
        let file = SectionRigs.url(in: song.folder)
        guard reads.allowsChange(to: file, .isNotMade) else { return }
        change(&rigs)
        let (rigs, folder) = (rigs, song.folder)
        reads.save("section rigs", ofSong: song.name, file: file) { try rigs.save(to: folder) }
    }
}
