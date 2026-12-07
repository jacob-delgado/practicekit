import AudioEngine
import SwiftUI
import Theory
import Tuner

/// The tuner (docs/design.md, *Guided step views*): the note, a needle from
/// flat to sharp with an in-tune band, what to do, and the six strings to
/// hear. `ownTuner`, when given, offers "I'll use my own tuner".
struct TunerView: View {
    @Bindable var model: TunerModel
    var ownTuner: (() -> Void)?

    var body: some View {
        VStack(spacing: 20) {
            note
            // One button stepping through the tunings: plainer than a long
            // menu, and an ordinary button to VoiceOver.
            Button("Tuning: \(model.tuning.name)") {
                let all = GuitarTuning.allCases
                let next = ((all.firstIndex(of: model.tuning) ?? 0) + 1) % all.count
                model.tuning = all[next]
            }
            .accessibilityHint("Changes to the next tuning")
            Needle(cents: model.reading?.cents)
                .frame(height: 60)
                .frame(maxWidth: 480)
            Text(model.reading?.advice ?? (model.isListening ? "Play one string" : " "))
                .font(.title3)
            strings
            HStack(spacing: 16) {
                Stepper("A = \(Int(model.reference)) Hz", value: $model.reference, in: 430...450)
                    .fixedSize()
                if let ownTuner {
                    Button("I'll Use My Own Tuner", action: ownTuner)
                }
            }
            if let problem = model.problem {
                Text(problem).multilineTextAlignment(.center)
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

    private var strings: some View {
        HStack(spacing: 12) {
            ForEach(Array(model.strings.enumerated()), id: \.offset) { _, string in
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
                    "Play the \(string.name == "e" ? "high E" : string.name) string")
            }
        }
    }
}

/// A scale from 50 cents flat to 50 sharp with the in-tune band in green
/// and a needle at the reading.
private struct Needle: View {
    let cents: Double?

    var body: some View {
        Canvas { context, size in
            let middle = size.width / 2
            let perCent = size.width / 100
            let band = CGRect(
                x: middle - TunerReading.inTuneCents * perCent, y: 0,
                width: 2 * TunerReading.inTuneCents * perCent, height: size.height)
            context.fill(
                Path(roundedRect: band, cornerRadius: 4), with: .color(.green.opacity(0.3)))
            for tick in stride(from: -50, through: 50, by: 10) {
                let x = middle + Double(tick) * perCent
                let length = tick == 0 ? size.height : size.height * 0.4
                var line = Path()
                line.move(to: CGPoint(x: x, y: size.height - length))
                line.addLine(to: CGPoint(x: x, y: size.height))
                context.stroke(line, with: .color(.secondary), lineWidth: tick == 0 ? 2 : 1)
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
            .accessibilityValue(
                cents.map {
                    abs($0) < TunerReading.inTuneCents ? "in tune" : "\(Int($0.rounded())) cents"
                } ?? "no note")
        }
    }
}

/// What a tuner hears in a preview: a synthesized string, silence, or no
/// input at all, so a preview needs no microphone or sound device.
@MainActor
final class PreviewInput: SampleSource {
    enum Signal {
        /// An open string sounding at `hertz`.
        case string(hertz: Double)
        /// Nothing played.
        case silence
        /// Nothing connected: starting fails.
        case unplugged

        /// The A string (110 Hz) played `cents` sharp, or flat when negative.
        static func aString(cents: Double) -> Signal {
            .string(hertz: 110 * pow(2, cents / 1_200))
        }
    }

    private struct Unplugged: Error {}

    private let signal: Signal
    private var task: Task<Void, Never>?

    init(_ signal: Signal) {
        self.signal = signal
    }

    func start(receive: @escaping @Sendable ([Float], Double) -> Void) throws {
        let hertz: Double
        switch signal {
        case .string(let sounding): hertz = sounding
        case .silence: hertz = 0
        case .unplugged: throw Unplugged()
        }
        let rate = 48_000.0
        task = Task {
            var start = 0
            while !Task.isCancelled {
                let block = (start..<start + 2_048).map { frame in
                    Float(0.3 * sin(2 * .pi * hertz * Double(frame) / rate))
                }
                start += 2_048
                receive(block, rate)
                try? await Task.sleep(for: .milliseconds(40))
            }
        }
    }

    func stop() {
        task?.cancel()
    }
}

extension TunerModel {
    /// A tuner for previews hearing `signal`, its reference strings silent;
    /// `allowed` false is a person who hasn't allowed the microphone.
    static func preview(_ signal: PreviewInput.Signal, allowed: Bool = true) -> TunerModel {
        TunerModel(source: PreviewInput(signal), silentReference: true, mayListen: { allowed })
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
    let model = TunerModel.preview(.string(hertz: 73.42 * pow(2, -30.0 / 1_200)))
    model.tuning = .dropD
    return TunerView(model: model, ownTuner: {})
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
