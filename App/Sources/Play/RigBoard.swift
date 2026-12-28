import AudioEngine
import PracticeVocabulary
import SwiftUI

/// A stompbox: its own finish, an LED with On or Off beside it, one row of
/// knobs, a name plate and a footswitch (docs/design.md, *Play*).
struct PedalView: View {
    /// A pedal's enamel, lighter at its top, as each make paints its own:
    /// its top dark enough for the white words drawn on it to meet 4.5:1
    /// (App/CLAUDE.md), measured at the top, where it is lightest: gate
    /// 5.5:1, drive 5.4:1, echo 5.5:1, room 5.8:1, and more off, faded
    /// toward the board.
    struct Finish {
        let top: Color
        let bottom: Color

        static let gate = Finish(
            top: Color(red: 0.36, green: 0.42, blue: 0.49),
            bottom: Color(red: 0.24, green: 0.29, blue: 0.35))
        static let drive = Finish(
            top: Color(red: 0.20, green: 0.47, blue: 0.30),
            bottom: Color(red: 0.14, green: 0.38, blue: 0.23))
        static let echo = Finish(
            top: Color(red: 0.24, green: 0.41, blue: 0.69),
            bottom: Color(red: 0.14, green: 0.27, blue: 0.49))
        static let room = Finish(
            top: Color(red: 0.46, green: 0.33, blue: 0.66),
            bottom: Color(red: 0.31, green: 0.20, blue: 0.47))
    }

    let name: String
    let finish: Finish
    @Binding var isOn: Bool
    let knobs: [(String, Binding<Double>)]

    var body: some View {
        VStack(spacing: 10) {
            // The light shows the state, as on a real pedal, its word
            // beside it; VoiceOver hears it from the footswitch.
            HStack(spacing: 5) {
                Circle()
                    .fill(isOn ? Color.red : Color(white: 0.25))
                    .frame(width: 9, height: 9)
                    .shadow(color: isOn ? .red : .clear, radius: 4)
                Text(isOn ? "On" : "Off")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
            HStack(spacing: 8) {
                ForEach(Array(knobs.enumerated()), id: \.offset) { _, knob in
                    Knob(label: knob.0, value: knob.1, size: 34)
                }
            }
            .foregroundStyle(.white)
            Text(name)
                .font(.system(.headline, design: .rounded).weight(.heavy))
                .foregroundStyle(.white)
                .accessibilityHidden(true)
            // A plain metal footswitch, with no state word on it, as on a
            // real pedal: a word there read as what pressing it does.
            Button {
                isOn.toggle()
            } label: {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.88), Color(white: 0.55)], startPoint: .top,
                            endPoint: .bottom)
                    )
                    .overlay(Circle().stroke(Color(white: 0.3), lineWidth: 1))
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
            .help("Turn \(name.capitalized) \(isOn ? "Off" : "On")")
            .accessibilityRepresentation {
                // A checkbox, which keeps its name on itself: a switch here
                // comes through on some macOS builds as a text beside a
                // switch with no name.
                Toggle("\(name.capitalized) pedal", isOn: $isOn).toggleStyle(.checkbox)
            }
        }
        .padding(12)
        // Off, its paint fades toward the board, never its words, which
        // keep their contrast.
        .background(
            LinearGradient(
                colors: [finish.top, finish.bottom], startPoint: .top, endPoint: .bottom
            )
            .opacity(isOn ? 1 : 0.85),
            in: .rect(cornerRadius: 10)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(name.capitalized) pedal")
    }
}

extension Color {
    /// The board the pedals stand on, dark as a pedalboard's carpet.
    static let pedalboard = Color(white: 0.2)
}

/// The amp head (tolex, a gold control panel, a jewel light) over its
/// cabinet's grille.
struct AmpView: View {
    @Binding var rig: Rig
    /// Whether the guitar is heard through it: its jewel light lit, as a
    /// pedal's LED is only when on.
    var isOn = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Knob(label: "Gain", value: $rig.amp.gain, size: 38)
                    .help("Gain: more is more distortion")
                Knob(label: "Bass", value: $rig.amp.bass, size: 38)
                Knob(label: "Middle", value: $rig.amp.middle, size: 38)
                Knob(label: "Treble", value: $rig.amp.treble, size: 38)
                // Amber, an amp's pilot light, not a red that reads as
                // recording.
                Circle()
                    .fill(isOn ? Color.orange : Color(white: 0.35))
                    .frame(width: 12, height: 12)
                    .shadow(color: isOn ? .orange : .clear, radius: 5)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Color(red: 0.2, green: 0.15, blue: 0.05))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 0.90, green: 0.80, blue: 0.53),
                        Color(red: 0.79, green: 0.65, blue: 0.35),
                        Color(red: 0.72, green: 0.57, blue: 0.29),
                    ],
                    startPoint: .top, endPoint: .bottom),
                in: .rect(cornerRadius: 4)
            )
            .padding(12)
            .background(Color(white: 0.13), in: .rect(cornerRadius: 10))
            // Black tolex keeps its edge on a dark window.
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.separator) }
            // Grille cloth: a weave both ways inside piping, with metal
            // corners, as a cabinet's front is finished.
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(white: 0.18))
                .overlay {
                    Canvas { context, size in
                        Self.weave(in: &context, size)
                    }
                    .padding(5)
                    .overlay {
                        RoundedRectangle(cornerRadius: 5)
                            .strokeBorder(Color(white: 0.55), lineWidth: 1.5)
                            .padding(4)
                    }
                    .clipShape(.rect(cornerRadius: 8))
                }
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator) }
                .overlay { CabinetCorners() }
                .frame(height: 70)
                .padding(.horizontal, 6)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Amp")
    }
}

extension AmpView {
    /// Grille cloth's weave: fine threads both ways across the cabinet.
    /// Each way's threads are one path, stroked once: threads one way never
    /// cross, so it draws as a stroke per thread did, and a knob dragged
    /// redraws it two strokes, not hundreds.
    fileprivate static func weave(in context: inout GraphicsContext, _ size: CGSize) {
        let thread = GraphicsContext.Shading.color(.white.opacity(0.09))
        var rising = Path()
        var falling = Path()
        for x in stride(from: -size.height, to: size.width, by: 4) {
            rising.move(to: CGPoint(x: x, y: 0))
            rising.addLine(to: CGPoint(x: x + size.height, y: size.height))
            falling.move(to: CGPoint(x: x, y: size.height))
            falling.addLine(to: CGPoint(x: x + size.height, y: 0))
        }
        context.stroke(rising, with: thread, lineWidth: 0.75)
        context.stroke(falling, with: thread, lineWidth: 0.75)
    }
}

/// A cabinet's metal corner protectors.
private struct CabinetCorners: View {
    var body: some View {
        GeometryReader { box in
            let side: CGFloat = 11
            ForEach(0..<4, id: \.self) { corner in
                RoundedRectangle(cornerRadius: 3)
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.78), Color(white: 0.5)],
                            startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .frame(width: side, height: side)
                    .position(
                        x: corner % 2 == 0 ? side / 2 : box.size.width - side / 2,
                        y: corner < 2 ? side / 2 : box.size.height - side / 2)
            }
        }
    }
}

#Preview("Drive pedal, on and off, on the board") {
    @Previewable @State var rig = Rig(name: "Crunch")
    @Previewable @State var isOn = true
    @Previewable @State var isOff = false
    HStack(spacing: 16) {
        PedalView(
            name: "DRIVE", finish: .drive, isOn: $isOn,
            knobs: [
                ("Drive", $rig.drive.drive), ("Tone", $rig.drive.tone),
                ("Level", $rig.drive.level),
            ]
        )
        PedalView(
            name: "DRIVE", finish: .drive, isOn: $isOff,
            knobs: [
                ("Drive", $rig.drive.drive), ("Tone", $rig.drive.tone),
                ("Level", $rig.drive.level),
            ]
        )
    }
    .padding()
    .background(Color.pedalboard)
}

#Preview("Gate pedal, off, on the board") {
    @Previewable @State var rig = Rig(name: "Clean")
    PedalView(
        name: "GATE", finish: .gate, isOn: $rig.gate.isOn,
        knobs: [("Threshold", $rig.gate.threshold)]
    )
    .padding()
    .background(Color.pedalboard)
}

#Preview("The amp") {
    @Previewable @State var rig = Rig(name: "Clean")
    AmpView(rig: $rig)
        .frame(width: 480)
        .padding()
}
