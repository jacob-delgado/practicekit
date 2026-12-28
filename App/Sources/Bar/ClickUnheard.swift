import SwiftUI

/// The bar's click while the metronome couldn't reach the speakers
/// (``MetronomeModel/problem``), in the start button's place: "No Click
/// Sound", a name where "Click" can't be read as a verb, as "Click Can't
/// Play" could, beside a metronome with a warning badge, or the badged
/// metronome alone where only an icon fits. Pressed, as ⌘K, it tries the
/// click again and starts it if it can (``Click/startTryingAgain(orShowWhy:)``);
/// else the Metronome window says why, as Amp Stopped opens Play.
struct ClickUnheard: View {
    /// How much of the sign fits.
    enum Fit {
        /// Its name beside its icon.
        case words
        /// Its icon alone, named to VoiceOver.
        case icon
        /// Its name where the room it's offered holds it, else its icon.
        case wordsWhereRoom
    }

    let fit: Fit
    /// Tries the click again, as ⌘K does.
    let tryAgain: () -> Void

    var body: some View {
        switch fit {
        case .words: sign.fixedSize()
        case .icon: sign.labelStyle(.iconOnly).fixedSize()
        case .wordsWhereRoom:
            ViewThatFits(in: .horizontal) {
                sign.fixedSize()
                sign.labelStyle(.iconOnly).fixedSize()
            }
        }
    }

    private var sign: some View {
        Button(action: tryAgain) {
            Label {
                Text(Self.name)
            } icon: {
                BadgedMetronome()
            }
            .lineLimit(1)
        }
        .help("The click can't reach your speakers or headphones. Try again (⌘K)")
        // Named with its icon alone too.
        .accessibilityLabel(Self.name)
    }

    private static let name = "No Click Sound"
}

/// The bar's metronome, with a warning sign at its corner: the click,
/// and that it can't play. The sign is 11 points, 23 by 21 pixels at 2×
/// with its mark 3 wide, where 9 points' was 19 by 16 with a mark of 2,
/// a stroke of one pixel on a 1× display. A ring of the button shows
/// through around it, cut from the metronome as SF Symbols' own badges
/// are, so the sign never runs into the glyph.
private struct BadgedMetronome: View {
    var body: some View {
        Image(systemName: "metronome")
            .overlay(alignment: .bottomTrailing) {
                sign(scaled: 1.3).blendMode(.destinationOut)
            }
            .compositingGroup()
            .overlay(alignment: .bottomTrailing) { sign(scaled: 1) }
            .accessibilityHidden(true)
    }

    /// The sign at the metronome's corner, `scale` its size about its
    /// center: larger, the ring cut around it.
    private func sign(scaled scale: CGFloat) -> some View {
        WarningSign()
            .font(.system(size: 11, weight: .bold))
            .scaleEffect(scale)
            .offset(x: 6, y: 4)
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
    VStack(alignment: .leading, spacing: 0) {
        ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
            HStack(spacing: 16) {
                ClickUnheard(fit: .words, tryAgain: {})
                ClickUnheard(fit: .icon, tryAgain: {})
            }
            .padding()
            .background(.background)
            .environment(\.colorScheme, scheme)
        }
    }
}
