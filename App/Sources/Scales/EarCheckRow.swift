import AudioEngine
import Practice
import SwiftUI
import Theory

/// The ear part of a mode's gate: five rounds the app plays and grades,
/// the mode or its home's major or minor over a drone; four right passes.
struct EarCheckRow: View {
    let step: ScaleStep
    let isPassed: Bool
    let pass: () -> Void
    @Environment(ScaleListener.self) private var listener
    @Environment(MetronomeModel.self) private var metronome
    @State private var check: EarCheck?

    /// The ear check of `step`, `isPassed` or not, as far as `check` has
    /// gone: nil until it starts. `pass` records it passed.
    init(
        step: ScaleStep, isPassed: Bool, check: EarCheck? = nil, pass: @escaping () -> Void
    ) {
        self.step = step
        self.isPassed = isPassed
        self.pass = pass
        _check = State(initialValue: check)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: isPassed ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isPassed ? .green : .secondary)
                    .accessibilityHidden(true)
                Text(status)
                Spacer()
                if check?.playing == nil {
                    Button("Start the Ear Check", action: start)
                }
            }
            if check?.playing != nil {
                HStack {
                    Button("Play It Again", systemImage: "arrow.counterclockwise", action: play)
                    ForEach([EarCheck.Sound.majorOrMinor, .mode], id: \.self) { sound in
                        Button(name(sound)) { answer(sound) }
                            .accessibilityIdentifier(identifier(sound))
                    }
                }
                .padding(.leading, 24)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Ear check")
    }

    private var status: String {
        switch check?.state {
        case .asking(let round, let right):
            "Round \(round + 1) of \(check?.rounds.count ?? 5): which did you hear? \(right) right so far."
        case .done(let right) where right >= EarCheck.needed:
            "Ear: \(right) of \(check?.rounds.count ?? 5) right. Passed."
        case .done(let right):
            "Ear: \(right) of \(check?.rounds.count ?? 5). Try again another day; it needs \(EarCheck.needed)."
        case nil:
            step.describe(.ear)
        }
    }

    /// "G Major" or "G Mixolydian", as a button says it.
    private func name(_ sound: EarCheck.Sound) -> String {
        let hearable = Hearable(step.scale)
        let line = sound == .mode ? hearable.line : hearable.yardstick
        return (line?.name ?? "").titleCased
    }

    private func start() {
        var generator = SystemRandomNumberGenerator()
        check = EarCheck.random(using: &generator)
        play()
    }

    private func play() {
        guard let playing = check?.playing else { return }
        listener.play(
            .alone(yardstick: playing == .majorOrMinor), of: Hearable(step.scale), click: metronome)
    }

    private func answer(_ heard: EarCheck.Sound) {
        check = check?.answering(heard)
        if check?.playing != nil {
            play()
            return
        }
        listener.play(.silent, of: Hearable(step.scale), click: metronome)
        if check?.isPassed == true { pass() }
    }

    /// Under UI test, the right answer is findable so tests can give it.
    private func identifier(_ sound: EarCheck.Sound) -> String {
        #if DEBUG
            if UITestLibrary.isActive, sound == check?.playing { return "ear-right-choice" }
        #endif
        return "ear-choice-\(sound == .mode ? "mode" : "major-or-minor")"
    }
}

/// The ear check of G Mixolydian's position 1, as the scale step's gate
/// lists it, `passed` or not, as far as `check` has gone.
@MainActor
private func earCheckPreview(passed: Bool, check: EarCheck? = nil) -> some View {
    EarCheckRow(
        step: ScaleStep(Scale(key: PitchClass(7), type: .mixolydian), .number(1)), isPassed: passed,
        check: check
    ) {}
    .environment(ScaleListener(offline: true))
    .environment(MetronomeModel(offline: true))
    .frame(width: 600, alignment: .leading)
    .padding()
}

#Preview("G Mixolydian, not started") {
    earCheckPreview(passed: false)
}

#Preview("G Mixolydian, passed") {
    earCheckPreview(passed: true)
}

/// A check whose rounds play the mode, then the major, in turn, answered
/// `heard`, in order.
private func earCheck(answered heard: [EarCheck.Sound]) -> EarCheck {
    let rounds: [EarCheck.Sound] = [.mode, .majorOrMinor, .mode, .majorOrMinor, .mode]
    return heard.reduce(EarCheck(rounds: rounds)) { $0.answering($1) }
}

#Preview("G Mixolydian, round 3 of 5, 2 right so far") {
    earCheckPreview(passed: false, check: earCheck(answered: [.mode, .majorOrMinor]))
}

#Preview("G Mixolydian, 4 of 5 right: passed") {
    earCheckPreview(
        passed: true,
        check: earCheck(answered: [.mode, .majorOrMinor, .mode, .majorOrMinor, .majorOrMinor]))
}

#Preview("G Mixolydian, 2 of 5 right: try another day") {
    earCheckPreview(
        passed: false,
        check: earCheck(answered: [.majorOrMinor, .mode, .mode, .majorOrMinor, .majorOrMinor]))
}
