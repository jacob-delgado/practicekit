import Metronome
import SwiftUI

/// The Metronome window's beat lights, each a button that steps its beat
/// on to the next level, with a line under them saying so.
struct BeatLightRow: View {
    let model: MetronomeModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            lights
            Text("Click a light to change its beat: strong accent, accent, normal or silent.")
                .font(.callout)
        }
    }

    /// A light a beat, with a gap between the bar's groups, so a grouping
    /// shows in where the lights fall as well as in their size. One row
    /// keyed by beat, so a light that starts or ends a group when clicked
    /// stays the same light, and keeps keyboard and VoiceOver focus.
    private var lights: some View {
        let groupStarts = Set(model.settings.beatGroups.dropFirst().map(\.lowerBound))
        return HStack(spacing: 10) {
            ForEach(0..<model.settings.beatsPerBar, id: \.self) { beat in
                light(beat).padding(.leading, groupStarts.contains(beat) ? 8 : 0)
            }
        }
        // As tall as a strong accent's light, so the form keeps still
        // whichever the bar has.
        .frame(minHeight: BeatLight.largest)
    }

    private func light(_ beat: Int) -> some View {
        let emphasis = model.settings.emphasis(ofBeat: beat)
        return Button {
            model.cycle(beat: beat)
        } label: {
            BeatLight(emphasis: emphasis, isLit: model.beat == beat)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Beat \(beat + 1): \(Self.word(emphasis))")
    }

    private static func word(_ emphasis: BeatEmphasis) -> String {
        switch emphasis {
        case .strongAccent: "strong accent"
        case .accent: "accent"
        case .normal: "normal"
        case .silent: "silent"
        }
    }
}

/// A beat's light, drawn alike in the Metronome window and the bar, at
/// `normal`, a plain beat's width: told apart by shape as well as color.
/// A plain beat is a blue light; an accent a larger amber one; a strong
/// accent larger still, marked ^ as a score marks one; a silent beat an
/// empty dashed ring. Unlit, a light is dimmed but keeps its color, so
/// the accents show while the click is stopped, and is outlined in gray,
/// so it stands out at 3:1 whatever its color; lit, it is full and
/// ringed, the only ring a light ever has.
struct BeatLight: View {
    let emphasis: BeatEmphasis
    let isLit: Bool
    var normal: CGFloat = 28

    /// The widest light in the window, a strong accent's.
    static let largest: CGFloat = 46

    var body: some View {
        light.frame(width: size, height: size).contentShape(.circle)
    }

    @ViewBuilder private var light: some View {
        if let color = emphasis.lightColor {
            Circle()
                .fill(color.opacity(isLit ? 1 : 0.6))
                .overlay(outline)
                .overlay { if emphasis == .strongAccent { marcato } }
        } else {
            // Its turn rings it solid, though it doesn't click.
            Circle().strokeBorder(
                isLit ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary),
                style: StrokeStyle(
                    lineWidth: outlineWidth,
                    dash: isLit ? [] : [outlineWidth * 2, outlineWidth * 2]))
        }
    }

    private var outline: some View {
        Circle().strokeBorder(
            isLit ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary),
            lineWidth: isLit ? max(1.5, outlineWidth * 1.6) : outlineWidth)
    }

    /// The strong accent's ^, dark on the amber in either appearance.
    private var marcato: some View {
        Image(systemName: "chevron.up")
            .font(.system(size: size * 0.42, weight: .heavy))
            .foregroundStyle(.black.opacity(isLit ? 0.85 : 0.6))
            .accessibilityHidden(true)
    }

    private var outlineWidth: CGFloat { max(1, normal * 1.5 / 28) }

    private var size: CGFloat {
        switch emphasis {
        case .strongAccent: normal * Self.largest / 28
        case .accent: normal * 38 / 28
        case .normal, .silent: normal
        }
    }
}

/// The beat of the bar a song's own click last played, for its lights,
/// as the view polling it a few dozen times a second last read it; nil
/// while it isn't heard. An object of its own, which only the lights
/// read, so a new beat draws them again and nothing around them, as the
/// polling view's own state, read in its body, would: the bar's click,
/// or the Metronome window's whole form.
@MainActor
@Observable
final class ShownBeat {
    /// The beat, 0 the accented one; nil while none is heard.
    var beat: Int?
}

extension BeatEmphasis {
    /// A beat's light's color, the same in the bar and the Metronome
    /// window: amber for an accent, strong or not, blue for a plain beat;
    /// none for a silent one, drawn as an empty dashed ring.
    var lightColor: Color? {
        switch self {
        case .strongAccent, .accent: .orange
        case .normal: .blue
        case .silent: nil
        }
    }
}

#Preview("4/4, beat 1 accented") {
    BeatLightRow(model: MetronomeModel(offline: true))
        .frame(width: 520)
        .padding()
}

#Preview("7/8 grouped 2+2+3, beat 7 set silent by hand") {
    let model = MetronomeModel(offline: true)
    let meter = Meter(beats: 7, noteValue: 8)
    model.settings.setMeter(meter)
    if let grouping = meter.groupings.first { model.settings.apply(.grouped(grouping)) }
    model.settings.setEmphasis(.silent, ofBeat: 6)
    return BeatLightRow(model: model)
        .frame(width: 520)
        .padding()
}

#Preview("7/8 grouped 2+2+3, dark") {
    let model = MetronomeModel(offline: true)
    let meter = Meter(beats: 7, noteValue: 8)
    model.settings.setMeter(meter)
    if let grouping = meter.groupings.first { model.settings.apply(.grouped(grouping)) }
    return BeatLightRow(model: model)
        .frame(width: 520)
        .padding()
        .preferredColorScheme(.dark)
}

/// Each kind of beat's light, unlit above and lit below, as the bar and
/// the Metronome window draw them while the click plays.
@MainActor
private func everyLight(normal: CGFloat) -> some View {
    Grid(horizontalSpacing: 16, verticalSpacing: 12) {
        ForEach([false, true], id: \.self) { isLit in
            GridRow {
                ForEach(BeatEmphasis.allCases, id: \.self) { emphasis in
                    BeatLight(emphasis: emphasis, isLit: isLit, normal: normal)
                }
            }
        }
    }
    .padding()
}

#Preview("Every light, unlit and lit") {
    everyLight(normal: 28)
}

#Preview("Every light, unlit and lit, the bar's size, dark") {
    everyLight(normal: 8)
        .preferredColorScheme(.dark)
}
