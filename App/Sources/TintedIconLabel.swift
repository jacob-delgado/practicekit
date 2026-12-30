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
        TintedIconLabel(title: sentence, systemImage: systemImage, tint: .success)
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

extension ShapeStyle where Self == Color {
    /// The app's one green, for a mark of something done right: a right
    /// answer, a check passed, a day practiced, a song imported, a pace
    /// kept, in tune. See ``successGreen`` for why it isn't the system's
    /// in the light appearance.
    static var success: Color { successGreen }

    /// A chart's one series, where Swift Charts would draw the accent: the
    /// person picks the accent, and a yellow series all but vanished on
    /// the card. The system's blue, as the first of several series is:
    /// 3.5:1 on the page light, 5.2:1 dark (the Cards and Stages charts'
    /// renders), over the 3:1 a mark needs.
    static var chartSeries: Color { .blue }
}

/// The system's green in the dark appearance, #30D158: 7.0:1 on a quiz
/// choice's #2B2B2B, 7.2:1 on the feedback's #292929 ("Answered right")
/// and 7.4:1 on the Journal calendar's #272727 ("A month of practice, a
/// short day"). In the light one the system's #34C759 measured 1.95:1
/// on a choice's #F0F0F0, 2.0:1 on the feedback's #F3F3F3, 2.0:1 on the
/// calendar's #F5F5F5 and 2.2:1 on the results' white, under the 3:1 a
/// mark needs; this darker green measured 3.98:1, 4.09:1, 4.17:1 (the
/// full day's dot and the short day's half alike) and 4.54:1 there, in
/// Retina renders of the same previews and "Today's results, two weeks
/// in" (2026-12-28).
private let successGreen = Color(
    nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? .systemGreen
            // The light appearance's own green: the system's fails the
            // 3:1 a mark needs there (App/CLAUDE.md, SF Symbols and
            // system colors).
            // swiftlint:disable:next system_colors_only
            : NSColor(srgbRed: 0, green: 0x89 / 255, blue: 0x32 / 255, alpha: 1)
    })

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
