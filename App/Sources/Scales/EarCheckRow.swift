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
    /// The button that starts a check, for VoiceOver once one ends: the
    /// answer buttons it was on are gone.
    @AccessibilityFocusState private var isStartFocused: Bool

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
                    .foregroundStyle(isPassed ? .success : .secondary)
                    .accessibilityHidden(true)
                Text(status).fixedSize(horizontal: false, vertical: true)
                Spacer()
                if check?.playing == nil, !isAdvising { startButton }
            }
            if let answered = check?.lastAnswered {
                said(answered).padding(.leading, 24)
            }
            // A miss's advice, "hear the two again, then try again", its
            // buttons in that order.
            if isAdvising {
                HStack {
                    ComparisonButton(scale: step.scale)
                    startButton
                }
                .padding(.leading, 24)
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
        .focusedSceneValue(\.answers, check?.playing != nil ? answerKeys : nil)
    }

    /// The two answers for the Answer menu, under their keys.
    private var answerKeys: AnswerKeys {
        AnswerKeys(
            answers: Self.answers.map { choice in
                AnswerKeys.Answer(
                    key: choice.key, title: name(choice.sound).titleCased,
                    give: { answer(choice.sound) })
            })
    }

    /// The two answers in their order, each with its key in the Answer
    /// menu, 1 and 2 as the Daily Quiz's choices are keyed, for a hand on
    /// the guitar.
    private static let answers: [(sound: EarCheck.Sound, key: Character)] = [
        (.majorOrMinor, "1"), (.mode, "2"),
    ]

    /// The button that answers `sound`, and its key beside it.
    private func answerButton(_ sound: EarCheck.Sound, key: Character) -> some View {
        HStack(spacing: 4) {
            Button(name(sound).titleCased) { answer(sound) }
                .help("\(name(sound).titleCased) (\(String(key)))")
                .accessibilityHint("Or press \(String(key)).")
                .accessibilityIdentifier(identifier(sound))
            KeyCap(symbol: String(key), key: String(key), style: .symbolOnly)
        }
    }

    /// How many rounds the check plays.
    private var rounds: Int { check?.rounds.count ?? EarCheck.roundCount }

    private var status: String { step.earStatus(check, isPassed: isPassed) }

    /// Whether the check just missed advises hearing the two again, as
    /// one missed once passed doesn't.
    private var isAdvising: Bool { check?.isPassed == false && check?.playing == nil && !isPassed }

    private var startButton: some View {
        Button(step.earStartTitle(after: check, isPassed: isPassed), action: start)
            .accessibilityFocused($isStartFocused)
    }

    /// "G major" or "G Mixolydian".
    private func name(_ sound: EarCheck.Sound) -> String {
        let hearable = Hearable(step.scale)
        let line = sound == .mode ? hearable.line : hearable.yardstick
        return line?.name ?? ""
    }

    /// The round just answered, right or not, and what it played, so
    /// each answer teaches the ear: "Round 3: right, that was G
    /// Mixolydian." A miss can be heard again, knowing what it was.
    private func said(_ answered: EarCheck.Answered) -> some View {
        HStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: answered.wasRight ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .foregroundStyle(answered.wasRight ? .success : .red)
                    .accessibilityHidden(true)
                Text(sentence(answered))
            }
            .accessibilityElement(children: .combine)
            if !answered.wasRight {
                Button("Hear That Again", systemImage: "speaker.wave.2") { play(answered.played) }
                    .help(
                        "Play \(name(answered.played)), what round \(answeredRound) played, again")
            }
        }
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
        check = check?.again(using: &generator) ?? EarCheck.random(using: &generator)
        play()
    }

    private func play() {
        guard let playing = check?.playing else { return }
        play(playing)
    }

    private func play(_ sound: EarCheck.Sound) {
        listener.play(
            .alone(yardstick: sound == .majorOrMinor), of: Hearable(step.scale), click: metronome)
    }

    private func answer(_ heard: EarCheck.Sound) {
        check = check?.answering(heard)
        guard let answered = check?.lastAnswered else { return }
        if check?.playing != nil {
            // VoiceOver stays on the button pressed, which the next round
            // keeps, so the answer's verdict is said aloud.
            AccessibilityNotification.Announcement(sentence(answered)).post()
            play()
            return
        }
        listener.play(.silent, of: Hearable(step.scale), click: metronome)
        if check?.isPassed == true { pass() }
        announceResult(after: answered)
    }

    /// Says the last round's verdict and the check's result, then moves
    /// VoiceOver to the button that starts the next check, the answer
    /// buttons it was on being gone. High priority: moving focus doesn't
    /// cut it short.
    private func announceResult(after answered: EarCheck.Answered) {
        var result = AttributedString("\(sentence(answered)) \(status)")
        result.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(result).post()
        isStartFocused = true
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
    .environment(ScaleListener(offline: true, pitchOfA: { .standard }))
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

/// A check playing `inTurn`, after `missesBefore` missed in a row, its
/// first `right` rounds answered right and the `wrong` after them wrong.
private func earCheck(right: Int, wrong: Int = 0, missesBefore: Int = 0) -> EarCheck {
    let heard = inTurn.prefix(right + wrong).enumerated().map { index, sound in
        index < right ? sound : (sound == .mode ? .majorOrMinor : .mode)
    }
    return heard.reduce(EarCheck(rounds: inTurn, missesBefore: missesBefore)) { $0.answering($1) }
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

#Preview("G Mixolydian, missed twice in a row: come back tomorrow") {
    earCheckPreview(passed: false, check: earCheck(right: 6, wrong: 4, missesBefore: 1))
}

#Preview("G Mixolydian, passed, then 7 of 10 right: it stays passed") {
    earCheckPreview(passed: true, check: earCheck(right: 7, wrong: 3))
}
