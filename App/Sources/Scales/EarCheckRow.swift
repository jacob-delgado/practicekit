import AudioEngine
import Practice
import SwiftUI
import Theory

/// The ear part of a mode's gate: ten rounds the app plays and grades,
/// the mode or its home's major or minor over a drone; nine right passes.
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
                    Button(startTitle, action: start)
                }
            }
            if let answered = check?.lastAnswered {
                said(answered).padding(.leading, 24)
            }
            if check?.playing != nil {
                HStack {
                    Button("Play It Again", systemImage: "arrow.counterclockwise", action: play)
                    ForEach(Self.answers, id: \.sound) { choice in
                        answerButton(choice.sound, key: choice.key)
                    }
                }
                .padding(.leading, 24)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Ear check")
    }

    /// The two answers in their order, each with its key, 1 and 2 as the
    /// Daily Quiz's choices are keyed, for a hand on the guitar.
    private static let answers: [(sound: EarCheck.Sound, key: Character)] = [
        (.majorOrMinor, "1"), (.mode, "2"),
    ]

    /// The button that answers `sound`, and its key beside it.
    private func answerButton(_ sound: EarCheck.Sound, key: Character) -> some View {
        HStack(spacing: 4) {
            Button(name(sound).titleCased) { answer(sound) }
                .keyboardShortcut(KeyEquivalent(key), modifiers: [])
                .help("\(name(sound).titleCased) (\(String(key)))")
                .accessibilityHint("Or press \(String(key)).")
                .accessibilityIdentifier(identifier(sound))
            KeyCap(symbol: String(key), key: String(key), style: .symbolOnly)
        }
    }

    /// How many rounds the check plays.
    private var rounds: Int { check?.rounds.count ?? EarCheck.roundCount }

    private var status: String {
        switch check?.state {
        case .asking(let round, let right):
            "Round \(round + 1) of \(rounds): which did you hear? \(right) right so far."
        case .done(let right) where right >= EarCheck.needed:
            "Ear: \(right) of \(rounds) right. Passed."
        case .done(let right):
            "Ear: \(right) of \(rounds) right; it needs \(EarCheck.needed). Hear the two again, then try again."
        case nil where isPassed:
            "Ear: passed. You told \(name(.majorOrMinor)) from \(name(.mode))."
        case nil:
            step.describe(.ear)
        }
    }

    /// What the button that starts a check says: missed, it is tried
    /// again, as the sentence beside it says; passed, checked again.
    private var startTitle: String {
        if case .done(let right) = check?.state, right < EarCheck.needed { return "Try Again" }
        return isPassed ? "Check Again" : "Start the Ear Check"
    }

    /// "G major" or "G Mixolydian".
    private func name(_ sound: EarCheck.Sound) -> String {
        let hearable = Hearable(step.scale)
        let line = sound == .mode ? hearable.line : hearable.yardstick
        return line?.name ?? ""
    }

    /// The round just answered, right or not, and what it played, so
    /// each answer teaches the ear: "Round 3: right, that was G
    /// Mixolydian."
    private func said(_ answered: EarCheck.Answered) -> some View {
        HStack(spacing: 6) {
            Image(systemName: answered.wasRight ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(answered.wasRight ? .green : .red)
                .accessibilityHidden(true)
            Text(sentence(answered))
        }
        .accessibilityElement(children: .combine)
    }

    /// "Round 3: right, that was G Mixolydian." or "Round 3: not quite,
    /// that was G major.", numbered so it isn't read as the round asked.
    private func sentence(_ answered: EarCheck.Answered) -> String {
        let verdict = answered.wasRight ? "right" : "not quite"
        return "Round \(answeredRound): \(verdict), that was \(name(answered.played))."
    }

    /// The round answered last, from 1: the one before the round asked,
    /// or the last once done.
    private var answeredRound: Int {
        if case .asking(let round, _) = check?.state { round } else { rounds }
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
        // VoiceOver stays on the button pressed, which the next round
        // keeps, so the answer's verdict is said aloud.
        if let answered = check?.lastAnswered {
            AccessibilityNotification.Announcement(sentence(answered)).post()
        }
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

/// The rounds of a check that plays the mode, then the major, in turn.
private let inTurn = (0..<EarCheck.roundCount).map {
    $0.isMultiple(of: 2) ? EarCheck.Sound.mode : .majorOrMinor
}

/// A check playing `inTurn`, its first `right` rounds answered right and
/// the `wrong` after them wrong.
private func earCheck(right: Int, wrong: Int = 0) -> EarCheck {
    let heard = inTurn.prefix(right + wrong).enumerated().map { index, sound in
        index < right ? sound : (sound == .mode ? .majorOrMinor : .mode)
    }
    return heard.reduce(EarCheck(rounds: inTurn)) { $0.answering($1) }
}

#Preview("G Mixolydian, round 3 of 10, 2 right so far") {
    earCheckPreview(passed: false, check: earCheck(right: 2))
}

#Preview("G Mixolydian, round 4 of 10, the last answer wrong") {
    earCheckPreview(passed: false, check: earCheck(right: 2, wrong: 1))
}

#Preview("G Mixolydian, 9 of 10 right: passed") {
    earCheckPreview(passed: true, check: earCheck(right: 9, wrong: 1))
}

#Preview("G Mixolydian, 7 of 10 right: try again") {
    earCheckPreview(passed: false, check: earCheck(right: 7, wrong: 3))
}
