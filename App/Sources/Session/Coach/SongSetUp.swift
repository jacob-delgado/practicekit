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
