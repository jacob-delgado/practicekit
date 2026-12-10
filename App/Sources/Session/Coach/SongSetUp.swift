import Practice
import SwiftUI

/// Sets the song up for a run that tests it, as a cold run that can count
/// or a review: full speed, in the band's key, and the song's guitar off
/// for the person to play, and for a review of one part, `part`, that
/// part looped as ``LoopPart`` loops it; gone once it is, however it was
/// set, a line in its place saying what is off. What was played before
/// is forgotten: a few bars heard slower, with the guitar, are none of
/// the run.
struct FullSpeedGuitarOff: View {
    let player: PlayerModel
    var part: SongFocus.Part?

    /// What is off once it is set, said, not only in the help, as the
    /// person hears less of the song: the "other" stem holds keys and pads
    /// too.
    static let guitarOff = "The song's guitar is off, and keys and pads with it."

    var body: some View {
        let loop = part.map { LoopPart.loop(of: $0, on: player) }
        let isLooped = loop.map { LoopPart.isLooping(player, over: $0) } ?? true
        if player.speed != 1 || !player.guitarIsSilent || player.keyShift != .none || !isLooped {
            Button(
                part.map { "Set Up the \($0.name)" }
                    ?? "Set Full Speed, Guitar Off"
            ) {
                if let loop { player.setLoop(loop) }
                player.speed = 1
                player.keyShift = .none
                player.turnGuitarOff()
                player.forgetPlayed()
            }
            .help(
                (part.map { "Loop the \($0.name) from a bar before it to a bar after, and play it" }
                    ?? "Play")
                    + " at full speed, in the song's own key, with the song's guitar off (No guitar in the mixer, which turns off keys and pads too)"
            )
        } else {
            Text(Self.guitarOff).fixedSize(horizontal: false, vertical: true)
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
/// forgotten.
struct LeftOffTempo: View {
    let player: PlayerModel
    let bpm: Int
    var why = "where you left off"

    var body: some View {
        if player.playingTempoBPM != bpm {
            Button("Set \(bpm) BPM") {
                player.play(atBPM: bpm)
                player.forgetPlayed()
            }
            .help("Play the song at \(bpm) BPM, \(why)")
        }
    }
}

/// Loops `part` from a bar before it, so the person comes in on time, to
/// a bar after it, so they play through its last change, at `bpm` when
/// given; gone once the loop is on it at that tempo. What was played
/// before is forgotten.
struct LoopPart: View {
    let player: PlayerModel
    let part: SongFocus.Part
    var bpm: Int?

    var body: some View {
        let loop = Self.loop(of: part, on: player)
        if !Self.isLooping(player, over: loop) || (bpm != nil && player.playingTempoBPM != bpm) {
            Button("Loop the \(part.name)" + (bpm.map { " at \($0) BPM" } ?? "")) {
                player.setLoop(loop)
                if let bpm { player.play(atBPM: bpm) }
                player.forgetPlayed()
            }
            .help(
                "Loop the \(part.name) from a bar before it to a bar after"
                    + (bpm.map { ", at \($0) BPM" } ?? ""))
        }
    }

    /// The loop over `part` on `player`: from a bar before it to a bar
    /// after, within the song.
    static func loop(of part: SongFocus.Part, on player: PlayerModel) -> ClosedRange<Double> {
        let start = max(0, part.seconds.lowerBound - player.barSeconds)
        let end = part.seconds.upperBound + player.barSeconds
        return start...(player.durationSeconds > 0 ? min(end, player.durationSeconds) : end)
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
/// What was played before is forgotten.
struct SetUpOnceMore: View {
    let player: PlayerModel
    let part: SongFocus.Part?
    let bpm: Int?
    let kind: ReviewTarget.Kind

    private var guitarOff: Bool { kind == .review }

    var body: some View {
        let loop = part.map { LoopPart.loop(of: $0, on: player) }
        let isSet =
            LoopPart.isLooping(player, over: loop)
            && (bpm == nil || player.playingTempoBPM == bpm)
            && (!guitarOff || player.guitarIsSilent)
        if !isSet {
            let what = part.map { "the \($0.name)" } ?? "the Whole Song"
            let tempo = bpm.map { " at \($0) BPM" } ?? ""
            Button("Play \(what)\(tempo)") {
                player.setLoop(loop)
                if let bpm { player.play(atBPM: bpm) }
                if guitarOff { player.turnGuitarOff() }
                player.forgetPlayed()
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
    FullSpeedGuitarOff(player: PlayerModel.preview())
        .frame(width: 244, alignment: .leading)
        .padding()
}

#Preview("Full speed, guitar off: set") {
    let player = PlayerModel.preview()
    player.mix[.other].isMuted = true
    return FullSpeedGuitarOff(player: player)
        .frame(width: 244, alignment: .leading)
        .padding()
}

#Preview("Left off at 80 BPM") {
    LeftOffTempo(player: PlayerModel.preview(), bpm: 80)
        .frame(width: 244, alignment: .leading)
        .padding()
}

#Preview("Loop a part") {
    LoopPart(
        player: PlayerModel.preview(),
        part: SongFocus.Part(id: "bridge", name: "Bridge", seconds: 95...120), bpm: 82
    )
    .frame(width: 244, alignment: .leading)
    .padding()
}

#Preview("Once more over a part") {
    SetUpOnceMore(
        player: PlayerModel.preview(),
        part: SongFocus.Part(id: "bridge", name: "Bridge", seconds: 95...120), bpm: 82,
        kind: .review
    )
    .frame(width: 244, alignment: .leading)
    .padding()
}

#Preview("Once more, the whole song") {
    SetUpOnceMore(player: PlayerModel.preview(), part: nil, bpm: 70, kind: .playThrough)
        .frame(width: 244, alignment: .leading)
        .padding()
}
