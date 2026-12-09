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

/// A beat's light, told apart by shape as well as color: an accent is a
/// larger amber light, a strong accent the same ringed, a normal beat a
/// blue one, and a silent beat an empty dashed ring. Each is outlined, so
/// it stands out from the card at 3:1 whatever its color. Lit, it is
/// brighter and ringed.
private struct BeatLight: View {
    let emphasis: BeatEmphasis
    let isLit: Bool

    /// The widest light, a strong accent's with its ring.
    static let largest: CGFloat = 48

    var body: some View {
        ZStack {
            if emphasis == .strongAccent {
                Circle().strokeBorder(isLit ? .primary : .secondary, lineWidth: 2)
            }
            light
                .overlay(Circle().stroke(.primary.opacity(isLit ? 0.8 : 0), lineWidth: 2))
                .frame(width: lightSize, height: lightSize)
        }
        .frame(width: size, height: size)
        .contentShape(.circle)
    }

    @ViewBuilder private var light: some View {
        if let color = emphasis.lightColor {
            disc(color)
        } else {
            Circle().strokeBorder(.secondary, style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
        }
    }

    /// A filled light: unlit, dimmer but still its color.
    private func disc(_ color: Color) -> some View {
        Circle()
            .fill(color.opacity(isLit ? 1 : 0.6))
            .overlay(Circle().strokeBorder(.secondary, lineWidth: 1.5))
    }

    /// The light itself, inside a strong accent's ring.
    private var lightSize: CGFloat { emphasis.isAccented ? 38 : 28 }

    private var size: CGFloat { emphasis == .strongAccent ? Self.largest : lightSize }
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
