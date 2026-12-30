import Library
import Practice
import PracticeVocabulary
import SwiftUI
import Theory

/// Sets the song up for a run that tests it, as a cold run that can count
/// or a review: full speed, in the band's key, and the song's guitar off
/// for the person to play, and for a review of one part, `part`, that
/// part looped as ``LoopPart`` loops it; gone once it is, however it was
/// set, a line in its place saying what is off, and Key, where the set-up
/// moved it, as the cold run's says it. The session sets it up (`setUp`),
/// keeping where Key was and forgetting what was played before: a few
/// bars heard slower, with the guitar, are none of the run.
struct FullSpeedGuitarOff: View {
    let player: PlayerModel
    var part: SongFocus.Part?
    /// The button's title, for the run it sets up; with none, what it
    /// sets.
    var title: String?
    let setUp: (PlayerModel, SongFocus.Part?) -> Void

    /// What is off once it is set, said, not only in the help, as the
    /// person hears less of the song (``Stem/noGuitarSaid``).
    static let guitarOff = "The song's guitar is off. " + Stem.noGuitarSaid

    var body: some View {
        let isLooped = part.map { LoopPart.isLooping(player, part: $0) } ?? true
        if !player.isSetUpForTheTest || !isLooped {
            Button(title ?? part.map { "Set Up the \($0.name)" } ?? "Set Full Speed, Guitar Off") {
                setUp(player, part)
            }
            .help(help)
        } else {
            Text(Self.guitarOff).fixedSize(horizontal: false, vertical: true)
            if let key = player.keyForTheTestSaid {
                Text(key).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// What the button sets, with what No guitar leaves.
    private var help: String {
        let play: String =
            part.map {
                "Loop the \($0.name) \(player.partLoop(over: $0).comesInSaid) to a bar after it, "
                    + "and play it"
            } ?? "Play"
        return play + " at full speed, in the band's key, with the song's guitar off. "
            + Stem.noGuitarSaid
    }
}

/// A cold run that can count, as its step set the song up for it: what
/// is set, and that the player's Bring the Guitar Back makes the run
/// practice, which doesn't count, said before it is pressed, as a cold run
/// can't be taken again; once brought back, that the run won't count, with
/// Turn the Guitar Off. A novice won't set it up before the first note.
/// With part of the band left out by a change in the mixer, what the mix
/// leaves out, with Bring the Band Back. Set up otherwise, it says what is
/// off, and ``FullSpeedGuitarOff`` sets it up again.
struct ColdRunSetUp: View {
    let player: PlayerModel
    /// Which day this run can be of those that pass the song
    /// (``ColdRunDay``); nil before the song's first, whose reason says
    /// it.
    let day: String?
    /// How many days of a clean cold run pass the song.
    let daysNeeded: Int
    /// What the step's set-up still holds: the person's own changes have
    /// ended part of it; nil when there is none.
    let held: TestSetUp?
    /// Sets the song up again, through the session.
    let setUp: (PlayerModel, SongFocus.Part?) -> Void
    /// Turns the song's guitar off again with the band heard, through the
    /// session, which holds it for the run.
    let turnGuitarOff: (PlayerModel) -> Void

    /// Which line shows: the run set up, the guitar the person brought
    /// back, the band their mix leaves out, or what else is off.
    private enum Shown: Equatable {
        case set, guitarBack, bandLeftOut, off
    }

    private var shown: Shown {
        if player.isSetUpForTheTest, player.guitarIsOff { return .set }
        guard player.isSetUpForTheTestWithTheGuitar else { return .off }
        // Back on only where the person brought it back: a player opened
        // with the guitar heard says what is off, as any song would.
        if player.guitarIsHeard { return held?.holdsTheGuitarOff == false ? .guitarBack : .off }
        return player.guitarIsLeftOutAlone ? .off : .bandLeftOut
    }

    /// What the step set, the tempo said once with full speed, "about"
    /// while it is estimated, as the Speed row says it; the song's guitar
    /// named, never the one in the person's hands; what of the person's
    /// mix the run changes, for this run only.
    var setUpSaid: String {
        let tempo =
            player.song.tempo.fullSpeedBPM.map { " (\(player.tempoCertainty.said($0)))" } ?? ""
        var set =
            "Set for today's cold run: full speed\(tempo), in the band's key, with the song's "
            + "guitar off. Play the guitar part yourself."
        if let band = player.bandBroughtBack { set += " For this run only: \(band)." }
        return set
    }

    /// What bringing the guitar back costs, said before it is: in words,
    /// not by the player's button, which can sit out of view below the
    /// song.
    static let practiceWithIt =
        Stem.noGuitarSaid
        + " With the song's guitar back on, this run is practice, and won't count."

    /// The guitar brought back: what the run is now.
    static let keptOn =
        "Guitar back on: this run is practice, and won't count toward playing the song alone."

    /// The guitar off, but part of the band left out with it, as with
    /// only the drums soloed or a change in the mixer that brought the
    /// person's own mix back: what it leaves out, and what the run needs
    /// to count.
    var bandLeftOut: String {
        let mix = player.heardMix
        let needed = mix.bandNeededSaid(but: .other)
        guard let leftOut = mix.bandLeftOutSaid(but: .other) else { return needed }
        return "Your mix has \(leftOut). " + needed
    }

    /// What is off for the run, said, then the capo the step still holds
    /// once the person moved Key; nil with neither.
    private var offSaid: String? {
        let said = [
            player.offForTheTest.said(daysNeeded: daysNeeded),
            player.capoHeldForTheTestSaid,
        ].compactMap(\.self)
        return said.isEmpty ? nil : said.joined(separator: " ")
    }

    /// The line `shown` puts in place of the set-up, as VoiceOver hears it.
    private func said(_ shown: Shown) -> String? {
        switch shown {
        case .set: [setUpSaid, player.keyForTheTestSaid].compactMap(\.self).joined(separator: " ")
        case .guitarBack: Self.keptOn
        case .bandLeftOut: bandLeftOut
        case .off: offSaid
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch shown {
            case .set:
                Text(setUpSaid).fixedSize(horizontal: false, vertical: true)
                if let key = player.keyForTheTestSaid {
                    Text(key).fixedSize(horizontal: false, vertical: true)
                }
                if let day { Text(day).fixedSize(horizontal: false, vertical: true) }
                Text(Self.practiceWithIt).fixedSize(horizontal: false, vertical: true)
            case .guitarBack:
                Text(Self.keptOn).fixedSize(horizontal: false, vertical: true)
                Button("Turn the Guitar Off") { turnGuitarOff(player) }
                    .help("Turn the song's guitar off again, so this run can count")
            case .bandLeftOut:
                Text(bandLeftOut).fixedSize(horizontal: false, vertical: true)
                Button("Bring the Band Back") { turnGuitarOff(player) }
                    .help(
                        "A cold run tests you playing with the whole band: hear drums, bass and vocals for this run, your mix kept as it is"
                    )
            case .off:
                if let offSaid { Text(offSaid).fixedSize(horizontal: false, vertical: true) }
                FullSpeedGuitarOff(player: player, title: "Set Up for the Cold Run", setUp: setUp)
            }
        }
        // The step changed the player as it began, before a note, and a
        // control the person changes can end the run's set-up: each said
        // to VoiceOver too, which hears nothing else change.
        .onChange(of: shown, initial: true) { before, now in
            guard now != before || now == .set else { return }
            if let said = said(now) { AccessibilityNotification.Announcement(said).post() }
        }
    }
}

/// Why a run of the whole song can't be played over the loop set, and
/// the button that clears it.
struct ClearTheLoop: View {
    let warning: String
    let player: PlayerModel?

    var body: some View {
        TintedIconLabel.problem(warning)
        Button("Clear Loop") { player?.setLoop(nil) }
            .help("Clear Loop (\\)")
    }
}

/// Sets the song to `bpm`, where it was left off unless `why` says
/// otherwise, while it plays at another; what was played before is
/// forgotten (`forgetPlayed`).
struct LeftOffTempo: View {
    let player: PlayerModel
    let bpm: Int
    var why = "where you left off"
    let forgetPlayed: (PlayerModel) -> Void

    var body: some View {
        if player.playingTempoBPM != bpm {
            Button("Set \(bpm) BPM") {
                player.play(atBPM: bpm)
                forgetPlayed(player)
            }
            .help("Play the song at \(bpm) BPM, \(why)")
        }
    }
}

/// Loops `part` as ``PartLoop`` does, from a bar before it where there is
/// one, so the person comes in on time, to a bar after it, so they play
/// through its last change, at `bpm` when
/// given; gone once the loop is on it at that tempo. What was played
/// before is forgotten (`forgetPlayed`).
struct LoopPart: View {
    let player: PlayerModel
    let part: SongFocus.Part
    let bpm: Int?
    let forgetPlayed: (PlayerModel) -> Void
    /// The button's title, without its tempo: "Loop the Verse".
    private let title: String
    /// What it loops, said in a sentence: "the Verse".
    private let said: String

    /// Loops `part`, named: "Loop the Verse".
    init(
        player: PlayerModel, part: SongFocus.Part, bpm: Int? = nil,
        forgetPlayed: @escaping (PlayerModel) -> Void
    ) {
        self.player = player
        self.part = part
        self.bpm = bpm
        self.forgetPlayed = forgetPlayed
        title = "Loop the \(part.name)"
        said = "the \(part.name)"
    }

    /// Loops the first stretch of a part's way back out, as the way out
    /// names it: "Loop All of Chorus".
    init(
        player: PlayerModel, wayOut: SongSections.WayOutLoop, bpm: Int?,
        forgetPlayed: @escaping (PlayerModel) -> Void
    ) {
        self.player = player
        part = wayOut.part
        self.bpm = bpm
        self.forgetPlayed = forgetPlayed
        title = wayOut.title
        said = wayOut.said
    }

    var body: some View {
        if !Self.isLooping(player, part: part) || (bpm != nil && player.playingTempoBPM != bpm) {
            Button(title + (bpm.map { " at \($0) BPM" } ?? "")) {
                player.loop(part)
                if let bpm { player.play(atBPM: bpm) }
                forgetPlayed(player)
            }
            .help(
                "Loop \(said) \(player.partLoop(over: part).comesInSaid) to a bar after it"
                    + (bpm.map { ", at \($0) BPM" } ?? ""))
        }
    }

    /// Whether `player` loops `part`, as looping it set, unchanged since:
    /// by the part's identity (``LoopMarker/loops(part:)``), as the bars
    /// around it are measured again once the song's beats are found; for
    /// a part the song's sections don't hold, by the seconds its loop
    /// spans, give or take what setting it rounds. With no part, whether
    /// it loops nothing.
    static func isLooping(_ player: PlayerModel, part: SongFocus.Part?) -> Bool {
        guard let part else { return player.loop == nil }
        if player.loopMarker.loops(part: part.id) { return true }
        guard !player.sections.all.contains(where: { $0.id == part.id }), let loop = player.loop
        else { return false }
        let range = player.partLoop(over: part).seconds
        return abs(loop.lowerBound - range.lowerBound) < 0.01
            && abs(loop.upperBound - range.upperBound) < 0.01
    }
}

/// Sets the song up as a review's run through was played, for its run
/// once more after the part it slipped in held: the loop cleared, or for
/// a run over one part, back on it; at the run's tempo, `bpm`, when the
/// song's is known; the song's guitar off for a review, as a play-through
/// plays along with it. Gone once it is.
/// What was played before is forgotten (`forgetPlayed`).
struct SetUpOnceMore: View {
    let player: PlayerModel
    let part: SongFocus.Part?
    let bpm: Int?
    let kind: ReviewTarget.Kind
    /// Turns the song's guitar off with the band heard, through the
    /// session, which holds it for the run.
    let turnGuitarOff: (PlayerModel) -> Void
    let forgetPlayed: (PlayerModel) -> Void

    private var guitarOff: Bool { kind == .review }

    var body: some View {
        let isSet =
            LoopPart.isLooping(player, part: part)
            && (bpm == nil || player.playingTempoBPM == bpm)
            && (!guitarOff || player.guitarIsLeftOutAlone)
        if !isSet {
            let what = part.map { "the \($0.name)" } ?? "the Whole Song"
            let tempo = bpm.map { " at \($0) BPM" } ?? ""
            Button("Play \(what)\(tempo)") {
                player.loop(part)
                if let bpm { player.play(atBPM: bpm) }
                if guitarOff { turnGuitarOff(player) }
                forgetPlayed(player)
            }
            .help(
                (part.map { "Loop the \($0.name) and play it" }
                    ?? "Clear the loop and play the whole song")
                    + "\(tempo), as the run was"
                    + (guitarOff ? ", with the song's guitar off" : ""))
        }
    }
}

#Preview("Full speed, guitar off: to set") {
    FullSpeedGuitarOff(player: PlayerModel.preview(), setUp: PlayerModel.setUpAsAStep)
        .frame(width: 244, alignment: .leading)
        .padding()
}

#Preview("Full speed, guitar off: set") {
    let player = PlayerModel.preview()
    PlayerModel.setUpAsAStep(player, looping: nil)
    return FullSpeedGuitarOff(player: player, setUp: PlayerModel.setUpAsAStep)
        .frame(width: 244, alignment: .leading)
        .padding()
}

#Preview("Today's cold run, set up over a mix without vocals") {
    let player = PlayerModel.preview()
    player.mix[.vocals].isMuted = true
    PlayerModel.setUpAsAStep(player, looping: nil)
    return ColdRunSetUp(
        player: player,
        day: "Day 1 of 2: clean today and on another day, and you can play Morning Light.",
        daysNeeded: 2, held: .whole, setUp: PlayerModel.setUpAsAStep,
        turnGuitarOff: PlayerModel.guitarOffAsAStep
    )
    .frame(width: 244, alignment: .leading)
    .padding()
}

#Preview("Today's cold run, Key moved for it from up 2 frets") {
    let player = PlayerModel.preview()
    player.keyShift = .up(2)
    PlayerModel.setUpAsAStep(player, looping: nil)
    return ColdRunSetUp(
        player: player, day: nil, daysNeeded: 2, held: .whole, setUp: PlayerModel.setUpAsAStep,
        turnGuitarOff: PlayerModel.guitarOffAsAStep
    )
    .frame(width: 244, alignment: .leading)
    .padding()
}

#Preview("Today's cold run, the guitar brought back") {
    let player = PlayerModel.preview()
    PlayerModel.setUpAsAStep(player, looping: nil)
    player.bringGuitarBack()
    return ColdRunSetUp(
        player: player,
        day: "Day 2 of 2: clean today and you can play Morning Light. Day 1 was Dec 9.",
        daysNeeded: 2, held: player.testSetUpHeld, setUp: PlayerModel.setUpAsAStep,
        turnGuitarOff: PlayerModel.guitarOffAsAStep
    )
    .frame(width: 244, alignment: .leading)
    .padding()
}

#Preview("Today's cold run, the mix changed after it was set up") {
    let player = PlayerModel.preview()
    player.mix[.vocals].isMuted = true
    PlayerModel.setUpAsAStep(player, looping: nil)
    player.changeStrip(.drums, to: player.shownMix[.drums])
    return ColdRunSetUp(
        player: player, day: nil, daysNeeded: 2, held: player.testSetUpHeld,
        setUp: PlayerModel.setUpAsAStep,
        turnGuitarOff: PlayerModel.guitarOffAsAStep
    )
    .frame(width: 244, alignment: .leading)
    .padding()
}

#Preview("Today's cold run, Key raised and slower") {
    let player = PlayerModel.preview()
    PlayerModel.setUpAsAStep(player, looping: nil)
    player.keyShift = .up(1)
    player.speed = 0.8
    return ColdRunSetUp(
        player: player, day: nil, daysNeeded: 2, held: player.testSetUpHeld,
        setUp: PlayerModel.setUpAsAStep,
        turnGuitarOff: PlayerModel.guitarOffAsAStep
    )
    .frame(width: 244, alignment: .leading)
    .padding()
}

#Preview("Today's cold run in A minor, Key moved back up, the capo still held off") {
    let player = PlayerModel.preview()
    player.likelyKey = ModalScale(home: PitchClass(9), mode: .aeolian)
    player.keyShift = .up(1)
    player.yourCapo = 1
    PlayerModel.setUpAsAStep(player, looping: nil)
    player.keyShift = .up(1)
    return ColdRunSetUp(
        player: player, day: nil, daysNeeded: 2, held: player.testSetUpHeld,
        setUp: PlayerModel.setUpAsAStep,
        turnGuitarOff: PlayerModel.guitarOffAsAStep
    )
    .frame(width: 244, alignment: .leading)
    .padding()
}

extension PlayerModel {
    /// Sets `player` up for a test as a session's step does, in a preview
    /// with no session.
    fileprivate static func setUpAsAStep(_ player: PlayerModel, looping part: SongFocus.Part?) {
        player.setUpForTheTest(looping: part)
        _ = player.hold(.whole, movedBefore: nil) { _ in }
    }

    /// Turns `player`'s guitar off with the band as a session's step does,
    /// in a preview with no session.
    fileprivate static func guitarOffAsAStep(_ player: PlayerModel) {
        let guitarOff = TestSetUp(holdsTheGuitarOff: true, holdsTheBand: true)
        _ = player.hold(guitarOff, movedBefore: nil) { _ in }
    }
}

#Preview("Left off at 80 BPM") {
    LeftOffTempo(player: PlayerModel.preview(), bpm: 80) { $0.forgetPlayed() }
        .frame(width: 244, alignment: .leading)
        .padding()
}

#Preview("Loop a part") {
    LoopPart(
        player: PlayerModel.preview(),
        part: SongFocus.Part(id: .bridge, name: "Bridge", seconds: 95...120), bpm: 82
    ) { $0.forgetPlayed() }
    .frame(width: 244, alignment: .leading)
    .padding()
}

#Preview("Loop a part's way out") {
    let sections = SongSections([
        SongSection(name: "Chorus", start: 45, end: 75, isConfirmed: false),
        SongSection(id: .bridge, name: "Hard bar", start: 52, end: 56),
    ])
    if let wayOut = sections.firstWayOut(from: .bridge) {
        LoopPart(player: PlayerModel.preview(), wayOut: wayOut, bpm: 80) { $0.forgetPlayed() }
            .frame(width: 244, alignment: .leading)
            .padding()
    }
}

#Preview("Once more over a part") {
    SetUpOnceMore(
        player: PlayerModel.preview(),
        part: SongFocus.Part(id: .bridge, name: "Bridge", seconds: 95...120), bpm: 82,
        kind: .review, turnGuitarOff: PlayerModel.guitarOffAsAStep,
        forgetPlayed: { $0.forgetPlayed() }
    )
    .frame(width: 244, alignment: .leading)
    .padding()
}

#Preview("Once more, the whole song") {
    SetUpOnceMore(
        player: PlayerModel.preview(), part: nil, bpm: 70, kind: .playThrough,
        turnGuitarOff: PlayerModel.guitarOffAsAStep, forgetPlayed: { $0.forgetPlayed() }
    )
    .frame(width: 244, alignment: .leading)
    .padding()
}
