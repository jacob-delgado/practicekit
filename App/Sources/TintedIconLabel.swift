import SwiftUI

/// A sentence behind a colored symbol: the words in the primary color, as
/// red or green text is too faint to read at body size, and the symbol's
/// color saying what kind of sentence it is.
struct TintedIconLabel: View {
    let title: String
    let systemImage: String
    let tint: Color

    var body: some View {
        Label {
            Text(title).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: systemImage).foregroundStyle(tint).accessibilityHidden(true)
        }
    }
}

extension TintedIconLabel {
    /// A problem, said in a sentence, behind a red warning sign.
    static func problem(_ sentence: String) -> TintedIconLabel {
        TintedIconLabel(title: sentence, systemImage: "exclamationmark.triangle.fill", tint: .red)
    }

    /// Something to know, said in a sentence, behind an information sign.
    static func notice(_ sentence: String) -> TintedIconLabel {
        TintedIconLabel(title: sentence, systemImage: "info.circle", tint: .accentColor)
    }

    /// Something done right, behind a green mark.
    static func success(
        _ sentence: String, systemImage: String = "checkmark.circle.fill"
    )
        -> TintedIconLabel
    {
        TintedIconLabel(title: sentence, systemImage: systemImage, tint: .green)
    }

    /// The sentence across the width its row leaves it, as beside a
    /// button, and never narrower than a few words. Its words wrap to
    /// their own height, so with no least width a window working out its
    /// smallest size found them a word a line, taller than the window,
    /// and the row's button went out of reach.
    func acrossTheRow() -> some View {
        frame(minWidth: 160, maxWidth: .infinity, alignment: .leading)
    }
}

#Preview("A problem, and something done right") {
    VStack(alignment: .leading, spacing: 12) {
        TintedIconLabel.problem(
            "The microphone couldn't be opened. Allow PracticeKit in System Settings › Privacy.")
        TintedIconLabel.success("Right")
        TintedIconLabel.success(
            "You passed G major, position 1.", systemImage: "checkmark.seal.fill"
        )
        .font(.headline)
    }
    .frame(width: 420, alignment: .leading)
    .padding()
}
