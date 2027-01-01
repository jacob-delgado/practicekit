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
    let learn: ((ModalScale) -> Void)?

    var body: some View {
        if model.likelyKey == nil, model.beatSearch != .underWay {
            line.hidden()
        } else {
            line
        }
    }

    /// The key beside its link where both fit on a line, else the link
    /// under it, so the key isn't wrapped beside the link's room; the
    /// link keeps its place hidden until the key is found.
    private var line: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                key
                link
            }
            VStack(alignment: .leading, spacing: 4) {
                key
                link
            }
        }
    }

    private var key: some View {
        Label(model.keyLine ?? "Finding the key…", systemImage: "music.quarternote.3")
            .font(.callout)
            .help(help)
    }

    @ViewBuilder private var link: some View {
        if let learn {
            let link = Button("Learn This Key") { model.likelyKey.map(learn) }
                .buttonStyle(.link)
                .help("Its key on the circle of fifths, the fretboard and its cards")
            if model.likelyKey == nil { link.hidden() } else { link }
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

// At the player's floor, less its insets: the link under the key, so
// neither wraps.
#Preview("At the player's floor") {
    VStack(alignment: .leading, spacing: 24) {
        KeyLine(model: .preview(), learn: { _ in })
        KeyLine(
            model: {
                let model = PlayerModel.preview()
                model.likelyKey = ModalScale(home: PitchClass(9), mode: .aeolian)
                return model
            }(), learn: { _ in })
    }
    .padding()
    .frame(width: 200)
}
