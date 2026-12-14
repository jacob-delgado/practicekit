import Library
import Practice
import SwiftUI
import Theory

/// Sets the song up for a run that tests it, as a cold run that can count
/// or a review: full speed, in the band's key, and the song's guitar off
/// for the person to play, and for a review of one part, `part`, that
/// part looped as ``LoopPart`` loops it; gone once it is, however it was
/// set, a line in its place saying what is off. The session sets it up
/// (`setUp`), keeping where Key was and forgetting what was played
/// before: a few bars heard slower, with the guitar, are none of the run.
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
        let loop = part.map { LoopPart.loop(of: $0, on: player) }
        let isLooped = loop.map { LoopPart.isLooping(player, over: $0) } ?? true
        if !player.isSetUpForTheTest || !isLooped {
            Button(title ?? part.map { "Set Up the \($0.name)" } ?? "Set Full Speed, Guitar Off") {
                setUp(player, part)
            }
            .help(help)
        } else {
            Text(Self.guitarOff).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// What the button sets, with what No guitar leaves.
    private var help: String {
        let play: String =
            part.map {
                "Loop the \($0.name) \(player.partLoop(over: $0).comesInSaid) to a bar after it, "
                    + "and play it"
            } ?? "Play"
        return play + " at full speed, in the song's own key, with the song's guitar off. "
            + Stem.noGuitarSaid
    }
}

/// A cold run that can count, as its step set the song up for it: what
/// is set, and that the player's Bring the Guitar Back makes the run
/// practice, which doesn't count, said before it is pressed, as a cold run
/// can't be taken again; once brought back, that the run won't count, with
/// Turn the Guitar Off. A novice won't set it up before the first note.
/// Set up otherwise, it says what is off, and ``FullSpeedGuitarOff`` sets
/// it up again.
struct ColdRunSetUp: View {
    let player: PlayerModel
    /// Which day this run can be of those that pass the song
    /// (``ColdRunDay``); nil before the song's first, whose reason says
    /// it.
    let day: String?
    /// How many days of a clean cold run pass the song.
    let daysNeeded: Int
    /// Where Key was before the step moved it back to the song's own.
    var keyBefore: KeyShift?
    /// Sets the song up again, through the session.
    let setUp: (PlayerModel, SongFocus.Part?) -> Void

    /// What the step set, the tempo said once with full speed, "about"
    /// while it is estimated, as the Speed row says it; the song's guitar
    /// named, never the one in the person's hands; what of the person's
    /// mix the run changes, for this run only; Key, when the step moved it
    /// back.
    var setUpSaid: String {
        let about = player.isTempoEstimated ? "about " : ""
        let tempo = player.song.info.fullSpeedBPM.map { " (\(about)\($0) BPM)" } ?? ""
        // Key left where it makes up for the song's tuning: the band's key
        // on the person's guitar.
        let key =
            player.keyShift == .none
            ? "in the song's own key" : "with Key \(player.heardKey.move) for the song's tuning"
        var set =
            "Set for today's cold run: full speed\(tempo), \(key), with the song's guitar off. "
            + "Play the guitar part yourself."
        if let band = player.bandBroughtBack { set += " For this run only: \(band)." }
        guard let keyBefore else { return set }
        return set + " " + KeysBeforeTheTest.movedSaid(from: keyBefore, recorded: player.likelyKey)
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
    /// only the drums soloed: what the run needs to count.
    static let bandLeftOut = "Drums, bass and vocals all need to be heard for this run to count."

    var body: some View {
        let isSet = player.isSetUpForTheTest && player.guitarIsOff
        VStack(alignment: .leading, spacing: 10) {
            if isSet {
                Text(setUpSaid).fixedSize(horizontal: false, vertical: true)
                if let day { Text(day).fixedSize(horizontal: false, vertical: true) }
                Text(Self.practiceWithIt).fixedSize(horizontal: false, vertical: true)
            } else if player.isSetUpForTheTestWithTheGuitar, player.guitarIsHeard {
                Text(Self.keptOn).fixedSize(horizontal: false, vertical: true)
                Button("Turn the Guitar Off") { player.turnGuitarOffForTheBand() }
                    .help("Turn the song's guitar off again, so this run can count")
            } else if player.isSetUpForTheTestWithTheGuitar, !player.guitarIsLeftOutAlone {
                Text(Self.bandLeftOut).fixedSize(horizontal: false, vertical: true)
                Button("Bring the Band Back") { player.turnGuitarOffForTheBand() }
                    .help("Hear drums, bass and vocals for this run, your mix kept as it is")
            } else {
                if let off = player.offForTheTest.said(daysNeeded: daysNeeded) {
                    Text(off).fixedSize(horizontal: false, vertical: true)
                }
                FullSpeedGuitarOff(player: player, title: "Set Up for the Cold Run", setUp: setUp)
            }
        }
        // The step changed the player as it began, before a note: said to
        // VoiceOver too, which hears nothing else change, Key's move with
        // it.
        .onChange(of: isSet, initial: true) { _, set in
            guard set else { return }
            AccessibilityNotification.Announcement(setUpSaid).post()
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
    var bpm: Int?
    let forgetPlayed: (PlayerModel) -> Void

    var body: some View {
        let loop = Self.loop(of: part, on: player)
        if !Self.isLooping(player, over: loop) || (bpm != nil && player.playingTempoBPM != bpm) {
            Button("Loop the \(part.name)" + (bpm.map { " at \($0) BPM" } ?? "")) {
                player.loop(part)
                if let bpm { player.play(atBPM: bpm) }
                forgetPlayed(player)
            }
            .help(
                "Loop the \(part.name) \(player.partLoop(over: part).comesInSaid) to a bar after it"
                    + (bpm.map { ", at \($0) BPM" } ?? ""))
        }
    }

    /// The loop over `part` on `player` (``PartLoop``).
    static func loop(of part: SongFocus.Part, on player: PlayerModel) -> ClosedRange<Double> {
        player.partLoop(over: part).seconds
    }

    /// Whether `player` loops `range`, give or take what setting it
    /// rounds; with no range, whether it loops nothing.
    static func isLooping(_ player: PlayerModel, over range: ClosedRange<Double>?) -> Bool {
        guard let loop = player.loop, let range else { return player.loop == nil && range == nil }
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
    let forgetPlayed: (PlayerModel) -> Void

    private var guitarOff: Bool { kind == .review }

    var body: some View {
        let loop = part.map { LoopPart.loop(of: $0, on: player) }
        let isSet =
            LoopPart.isLooping(player, over: loop)
            && (bpm == nil || player.playingTempoBPM == bpm)
            && (!guitarOff || player.guitarIsLeftOutAlone)
        if !isSet {
            let what = part.map { "the \($0.name)" } ?? "the Whole Song"
            let tempo = bpm.map { " at \($0) BPM" } ?? ""
            Button("Play \(what)\(tempo)") {
                player.loop(part)
                if let bpm { player.play(atBPM: bpm) }
                if guitarOff { player.turnGuitarOffForTheBand() }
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
    FullSpeedGuitarOff(player: PlayerModel.preview()) { $0.setUpForTheTest(looping: $1) }
        .frame(width: 244, alignment: .leading)
        .padding()
}

#Preview("Full speed, guitar off: set") {
    let player = PlayerModel.preview()
    player.turnGuitarOff()
    return FullSpeedGuitarOff(player: player) { $0.setUpForTheTest(looping: $1) }
        .frame(width: 244, alignment: .leading)
        .padding()
}

#Preview("Today's cold run, set up over a mix without vocals") {
    let player = PlayerModel.preview()
    player.mix[.vocals].isMuted = true
    player.turnGuitarOffForTheBand()
    return ColdRunSetUp(
        player: player,
        day: "Day 1 of 2: clean today and on another day, and you can play Morning Light.",
        daysNeeded: 2
    ) { $0.setUpForTheTest(looping: $1) }
    .frame(width: 244, alignment: .leading)
    .padding()
}

#Preview("Today's cold run, the guitar brought back") {
    ColdRunSetUp(
        player: PlayerModel.preview(),
        day: "Day 2 of 2: clean today and you can play Morning Light. Day 1 was Dec 9.",
        daysNeeded: 2
    ) { $0.setUpForTheTest(looping: $1) }
    .frame(width: 244, alignment: .leading)
    .padding()
}

#Preview("Today's cold run, only the drums soloed") {
    let player = PlayerModel.preview()
    player.mix[.drums].isSoloed = true
    return ColdRunSetUp(player: player, day: nil, daysNeeded: 2) {
        $0.setUpForTheTest(looping: $1)
    }
    .frame(width: 244, alignment: .leading)
    .padding()
}

#Preview("Today's cold run, Key raised and slower") {
    let player = PlayerModel.preview()
    player.setUpForTheTest()
    player.keyShift = .up(1)
    player.speed = 0.8
    return ColdRunSetUp(player: player, day: nil, daysNeeded: 2) {
        $0.setUpForTheTest(looping: $1)
    }
    .frame(width: 244, alignment: .leading)
    .padding()
}

#Preview("Left off at 80 BPM") {
    LeftOffTempo(player: PlayerModel.preview(), bpm: 80) { $0.forgetPlayed() }
        .frame(width: 244, alignment: .leading)
        .padding()
}

#Preview("Loop a part") {
    LoopPart(
        player: PlayerModel.preview(),
        part: SongFocus.Part(id: "bridge", name: "Bridge", seconds: 95...120), bpm: 82
    ) { $0.forgetPlayed() }
    .frame(width: 244, alignment: .leading)
    .padding()
}

#Preview("Once more over a part") {
    SetUpOnceMore(
        player: PlayerModel.preview(),
        part: SongFocus.Part(id: "bridge", name: "Bridge", seconds: 95...120), bpm: 82,
        kind: .review
    ) { $0.forgetPlayed() }
    .frame(width: 244, alignment: .leading)
    .padding()
}

#Preview("Once more, the whole song") {
    SetUpOnceMore(player: PlayerModel.preview(), part: nil, bpm: 70, kind: .playThrough) {
        $0.forgetPlayed()
    }
    .frame(width: 244, alignment: .leading)
    .padding()
}
