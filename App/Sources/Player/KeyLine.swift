import SwiftUI
import Theory

/// The song's key under its title, "Probably A minor", or "Key: A minor"
/// once chosen, with a link to learn it.
///
/// The player finds the key a moment after the song shows, so until then
/// the line says it is finding it, and after a search that found none it
/// keeps its space, empty: a line arriving later would push every control
/// below it down a line, under a pointer about to click one.
struct KeyLine: View {
    let model: PlayerModel
    let learn: ((Key) -> Void)?

    var body: some View {
        if model.likelyKey == nil, model.beatSearch != .underWay {
            line.hidden()
        } else {
            line
        }
    }

    private var line: some View {
        HStack {
            Label(model.keyLine ?? "Finding the key…", systemImage: "music.quarternote.3")
                .font(.callout)
                .help(help)
            if let learn {
                // A minor key or a mode is on the circle with the major key
                // of its notes.
                let link = Button("Learn This Key") { model.likelyKey.map { learn($0.parent) } }
                    .buttonStyle(.link)
                    .help("Its key on the circle of fifths, the fretboard and its cards")
                if model.likelyKey == nil { link.hidden() } else { link }
            }
        }
    }

    private var help: String {
        guard model.likelyKey != nil else { return "Working out the song's key from its sound." }
        return model.isKeyChosen
            ? "The key you chose for the song."
            : "A guess from the song's chords and sound: it can be wrong. Correct it in the song's chord changes, under Choose Shapes."
    }
}

#Preview("A key found") {
    let model = PlayerModel.preview()
    model.likelyKey = ModalScale(home: PitchClass(9), mode: .aeolian)
    return KeyLine(model: model, learn: { _ in }).padding().frame(width: 360)
}

#Preview("Finding the key") {
    KeyLine(model: .preview(), learn: { _ in }).padding().frame(width: 360)
}
