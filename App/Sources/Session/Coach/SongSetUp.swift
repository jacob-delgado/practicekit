import Practice
import SwiftUI

/// Sets the song up for a run that tests it, as a cold run that can count
/// or a review: full speed, in the band's key, and the song's guitar off
/// for the person to play; gone once it is, however it was set, a line in
/// its place saying what is off. What was played before is forgotten: a
/// few bars heard slower, with the guitar, are none of the run.
struct FullSpeedGuitarOff: View {
    let player: PlayerModel

    /// What is off once it is set, said, not only in the help, as the
    /// person hears less of the song: the "other" stem holds keys and pads
    /// too.
    static let guitarOff = "The song's guitar is off, and keys and pads with it."

    var body: some View {
        if player.speed != 1 || !player.guitarIsSilent || player.keyShift != .none {
            Button("Set Full Speed, Guitar Off") {
                player.speed = 1
                player.keyShift = .none
                player.turnGuitarOff()
                player.forgetPlayed()
            }
            .help(
                "Play at full speed, in the song's own key, with the song's guitar off (No guitar in the mixer, which turns off keys and pads too)"
            )
        } else {
            Text(Self.guitarOff).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Sets the song to `bpm`, where it was left off, while it plays at
/// another; what was played before is forgotten.
struct LeftOffTempo: View {
    let player: PlayerModel
    let bpm: Int

    var body: some View {
        if player.playingTempoBPM != bpm {
            Button("Set \(bpm) BPM") {
                player.play(atBPM: bpm)
                player.forgetPlayed()
            }
            .help("Play the song at \(bpm) BPM, where you left off")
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
        let start = max(0, part.seconds.lowerBound - player.barSeconds)
        let end = part.seconds.upperBound + player.barSeconds
        let loop = start...(player.durationSeconds > 0 ? min(end, player.durationSeconds) : end)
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

    /// Whether `player` loops `range`, give or take what setting it rounds.
    private static func isLooping(_ player: PlayerModel, over range: ClosedRange<Double>) -> Bool {
        guard let loop = player.loop else { return false }
        return abs(loop.lowerBound - range.lowerBound) < 0.01
            && abs(loop.upperBound - range.upperBound) < 0.01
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
