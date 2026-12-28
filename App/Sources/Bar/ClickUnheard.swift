import SwiftUI

/// The bar's click while the metronome couldn't reach the speakers
/// (``MetronomeModel/problem``), in the start button's place: the warning
/// sign alone, as the button is an icon, named "Click Can't Play", which
/// opens the Metronome window, whose sentence says why and whose Try
/// Again makes the click anew, as Amp Stopped opens Play. Its help tag
/// says why too.
struct ClickUnheard: View {
    /// Why, as the Metronome window says it.
    let why: String
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button {
            openWindow(id: "metronome")
        } label: {
            Label {
                Text("Click Can't Play")
            } icon: {
                WarningSign()
            }
        }
        .labelStyle(.iconOnly)
        .fixedSize()
        .help("\(why) Show the Metronome window.")
        .accessibilityHint("Opens the Metronome window")
    }
}

/// The warning sign of something in the bar that stopped or can't play,
/// its mark black on the yellow: the yellow alone measured 1.3:1 on the
/// bar's button in the light appearance, under the 3:1 a mark needs. The
/// black mark measured 13.9:1 on the yellow in the light appearance and
/// 14.9:1 in the dark, in the previews' renders.
struct WarningSign: View {
    var body: some View {
        Image(systemName: "exclamationmark.triangle.fill")
            .symbolRenderingMode(.palette)
            .foregroundStyle(.black, .yellow)
            .accessibilityHidden(true)
    }
}

#Preview("Couldn't reach the speakers, light and dark") {
    let why =
        "The metronome could not reach your speakers or headphones. Check Sound settings, then try again."
    HStack(spacing: 0) {
        ClickUnheard(why: why)
            .padding()
        ClickUnheard(why: why)
            .padding()
            .background(.background)
            .environment(\.colorScheme, .dark)
    }
}
