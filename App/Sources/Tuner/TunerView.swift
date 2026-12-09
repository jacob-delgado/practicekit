import AudioEngine
import SwiftUI
import Theory
import Tuner

/// The tuner (docs/design.md, *Guided step views*): the note, a needle from
/// flat to sharp with an in-tune band, what to do, and the six strings to
/// hear. `ownTuner`, when given, offers "I'll use my own tuner". The pitch
/// of A is set in Settings › Advanced; it shows here only when it isn't
/// 440 Hz, so a pitch changed there is never forgotten.
struct TunerView: View {
    @Bindable var model: TunerModel
    var ownTuner: (() -> Void)?
    @AppStorage(AppSettings.tuningPitch, store: AppSettings.store) private var pitch = 440.0

    var body: some View {
        VStack(spacing: 20) {
            if let problem = model.problem {
                unheard(problem)
            } else {
                note
            }
            TuningChooser(tuning: $model.tuning)
            Needle(cents: model.reading?.cents)
                .frame(height: 60)
                .frame(maxWidth: 480)
            Text(model.reading?.advice ?? (model.isListening ? "Play one string" : " "))
                .font(.title3)
            strings
            if Int(pitch) != 440 {
                Text("Tuning to A = \(Int(pitch)) Hz, as set in Settings › Advanced")
            }
            if let ownTuner {
                Button("I'll Use My Own Tuner", action: ownTuner)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task { await model.start() }
        .onDisappear { model.stop() }
    }

    private var note: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(model.reading?.note ?? "–")
                .font(.system(size: 96, weight: .semibold))
                .foregroundStyle(model.reading?.isInTune == true ? .green : .primary)
            if let octave = model.reading?.octave {
                Text("\(octave)").font(.title)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.reading.map { "\($0.note) \($0.octave)" } ?? "No note")
        .accessibilityAddTraits(.isStaticText)
    }

    /// In the note's place, where the eye goes first: why the tuner can't
    /// hear, and the way to let it.
    private func unheard(_ problem: InputProblem) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "mic.slash")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            InputProblemView(problem: problem, alignment: .center)
                .frame(maxWidth: 420)
        }
    }

    private var strings: some View {
        HStack(spacing: 12) {
            ForEach(Array(model.strings.enumerated()), id: \.offset) { index, string in
                Button {
                    model.pluck(string)
                } label: {
                    Text(string.name)
                        .font(.title2.bold())
                        .frame(width: 44, height: 44)
                        .background(
                            model.reading?.string == string
                                ? Color.accentColor.opacity(0.3) : .clear,
                            in: .circle)
                }
                .buttonStyle(.bordered)
                .clipShape(.circle)
                .accessibilityLabel(
                    "Play the \(Self.spoken(string, isTop: index == model.strings.count - 1)) string"
                )
            }
        }
    }

    /// A string's name as VoiceOver reads it: the top string, written in
    /// lowercase, is the high one ("high E♭" in E♭ standard).
    private static func spoken(_ string: GuitarString, isTop: Bool) -> String {
        isTop ? "high \(string.name.uppercased())" : string.name
    }
}

/// The tuning, on a button that lists every tuning to choose from, as a
/// menu does. The list is a popover of radio buttons, not a menu: SwiftUI's
/// menu button fails the accessibility audit's action check.
private struct TuningChooser: View {
    @Binding var tuning: GuitarTuning
    @State private var isChoosing = false

    var body: some View {
        Button {
            isChoosing = true
        } label: {
            HStack(spacing: 6) {
                Text("Tuning: \(tuning.name)")
                Image(systemName: "chevron.down").font(.caption).accessibilityHidden(true)
            }
        }
        .accessibilityLabel("Tuning: \(tuning.name)")
        .accessibilityHint("Lists the tunings to choose from")
        .popover(isPresented: $isChoosing, arrowEdge: .bottom) {
            // Choosing one closes the list, as choosing from a menu does.
            Picker("Tuning", selection: Binding(get: { tuning }, set: choose)) {
                ForEach(GuitarTuning.allCases, id: \.self) { Text($0.name).tag($0) }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            .padding(16)
        }
    }

    private func choose(_ chosen: GuitarTuning) {
        tuning = chosen
        isChoosing = false
    }
}

/// A scale from 50 cents flat to 50 sharp, ♭ and ♯ at its ends, with a
/// needle at the reading. The in-tune band and the full-height middle mark
/// show only once a note is heard: before that, nothing on it looks in
/// tune.
private struct Needle: View {
    let cents: Double?

    var body: some View {
        HStack(spacing: 10) {
            end("♭")
            scale
            end("♯")
        }
    }

    /// An end of the scale, for the eye: VoiceOver reads the needle as
    /// sharp or flat.
    private func end(_ symbol: String) -> some View {
        Text(symbol)
            .font(.title.weight(.semibold))
            .accessibilityHidden(true)
    }

    private var scale: some View {
        Canvas { context, size in
            let middle = size.width / 2
            let perCent = size.width / 100
            if cents != nil {
                let band = CGRect(
                    x: middle - TunerReading.inTuneCents * perCent, y: 0,
                    width: 2 * TunerReading.inTuneCents * perCent, height: size.height)
                context.fill(
                    Path(roundedRect: band, cornerRadius: 4), with: .color(.green.opacity(0.3)))
            }
            for tick in stride(from: -50, through: 50, by: 10) {
                let isTarget = tick == 0 && cents != nil
                let x = middle + Double(tick) * perCent
                let length = isTarget ? size.height : size.height * 0.4
                var line = Path()
                line.move(to: CGPoint(x: x, y: size.height - length))
                line.addLine(to: CGPoint(x: x, y: size.height))
                context.stroke(line, with: .color(.secondary), lineWidth: isTarget ? 2 : 1)
            }
            if let cents {
                let x = middle + max(-50, min(50, cents)) * perCent
                let inTune = abs(cents) < TunerReading.inTuneCents
                var needle = Path()
                needle.move(to: CGPoint(x: x, y: 0))
                needle.addLine(to: CGPoint(x: x, y: size.height))
                context.stroke(needle, with: .color(inTune ? .green : .orange), lineWidth: 4)
            }
        }
        .accessibilityRepresentation {
            // A level indicator: SwiftUI's Gauge reaches accessibility with
            // no standard role.
            ProgressView(value: (max(-50, min(50, cents ?? 0)) + 50) / 100) {
                Text("Tuning needle")
            }
            .accessibilityValue(Self.words(for: cents))
        }
    }

    /// The needle as VoiceOver reads it, in the advice's words: how far
    /// shows in the drawing, never as cents.
    private static func words(for cents: Double?) -> String {
        guard let cents else { return "no note" }
        if abs(cents) < TunerReading.inTuneCents { return "in tune" }
        return cents > 0 ? "sharp" : "flat"
    }
}

#Preview("A string, 8 cents sharp") {
    TunerView(model: .preview(.aString(cents: 8)))
        .frame(width: 560, height: 480)
}

#Preview("A string in tune") {
    TunerView(model: .preview(.aString(cents: 1)))
        .frame(width: 560, height: 480)
}

#Preview("Waiting for a string") {
    TunerView(model: .preview(.silence))
        .frame(width: 560, height: 480)
}

#Preview("Drop D, low string flat, with own tuner") {
    TunerView(
        model: .preview(.string(hertz: 73.42 * pow(2, -30.0 / 1_200)), tuning: .dropD),
        ownTuner: {}
    )
    .frame(width: 560, height: 480)
}

#Preview("E♭ standard, low string flat, read in flats") {
    TunerView(
        model: .preview(
            .string(hertz: 77.78 * pow(2, -20.0 / 1_200)), tuning: .halfStepDown)
    )
    .frame(width: 560, height: 480)
}

#Preview("Tuning to A = 442 Hz, set in Settings") {
    TunerView(model: .preview(.string(hertz: 110.5), pitch: 442))
        .frame(width: 560, height: 480)
}

#Preview("Microphone not allowed") {
    TunerView(model: .preview(.silence, allowed: false))
        .frame(width: 560, height: 480)
}

#Preview("No input connected") {
    TunerView(model: .preview(.unplugged))
        .frame(width: 560, height: 480)
}

#Preview("A string sharp, dark") {
    TunerView(model: .preview(.aString(cents: 8)))
        .frame(width: 560, height: 480)
        .preferredColorScheme(.dark)
}
