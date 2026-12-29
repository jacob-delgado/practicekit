import PracticeVocabulary
import Quiz
import SwiftUI
import Theory

/// One question: its rank and topic, the prompt with what goes with it,
/// the choices (1 to 4, or T and F), then whether it was right and why.
struct QuizQuestionView: View {
    let model: QuizModel

    var body: some View {
        if let asked = model.current {
            let question = asked.item.question
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    Text("Question \(asked.order + 1) of \(QuizPlanner.length)")
                    RankBadge(rank: question.rank, holder: .question)
                    Text(question.topic.title).font(.caption)
                    if asked.item.isReview {
                        Text("Review").font(.caption)
                    }
                }
                Text(question.prompt).font(.title2.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                QuizPresentationView(presentation: question.presentation) { model.replay() }
                Choices(model: model, asked: asked)
                if let outcome = asked.outcome {
                    Feedback(question: question, outcome: outcome) { model.playContrast() }
                    Button(asked.order + 1 < QuizPlanner.length ? "Next Question" : "See Results") {
                        model.next()
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
            .id(asked.order)
        }
    }
}

/// The choices as buttons, keyed 1 to 4 (T and F for True/False) in the
/// Answer menu; after answering, the right one is marked, and a wrong pick
/// too.
private struct Choices: View {
    let model: QuizModel
    let asked: QuizRun.Asked

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(asked.item.choices.enumerated()), id: \.offset) { index, choice in
                let key = key(of: index)
                if asked.outcome == nil {
                    Button {
                        model.answer(index)
                    } label: {
                        row(key, choice)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(choice)
                    .accessibilityHint("Key \(key)")
                    .accessibilityIdentifier(identifier(index))
                } else {
                    // Answered, the choices stay as readable as before: a
                    // disabled button would dim them below the contrast
                    // text needs. The model takes one answer only.
                    answered(key, choice, ChoiceMark(of: index, in: asked))
                        .padding(.horizontal, 8)
                        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 6))
                }
            }
        }
        .focusedSceneValue(\.answers, asked.outcome == nil ? answers : nil)
    }

    /// The key that gives choice `index`: 1 to 4, or T and F.
    private func key(of index: Int) -> String {
        guard asked.item.question.format == .trueFalse else { return "\(index + 1)" }
        return index == 0 ? "T" : "F"
    }

    /// Each choice for the Answer menu, under its key.
    private var answers: AnswerKeys {
        AnswerKeys(
            answers: asked.item.choices.enumerated().map { index, choice in
                AnswerKeys.Answer(
                    key: Character(key(of: index).lowercased()), title: choice,
                    give: { [model] in model.answer(index) })
            })
    }

    private func row(_ key: String, _ choice: String) -> some View {
        HStack(spacing: 10) {
            keyText(key)
            Text(choice).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
    }

    /// An answered choice, its mark beside its words, where the eye is,
    /// not across the row from them. Its words alone are its element,
    /// said with the mark: the audit measures an element's whole frame,
    /// and a short answer's across the row's width ("D", 11:1 alone)
    /// failed as the fill around it.
    private func answered(_ key: String, _ choice: String, _ mark: ChoiceMark?) -> some View {
        HStack(spacing: 10) {
            keyText(key)
            Text(choice)
                .accessibilityLabel(mark.map { "\(choice), \($0.words)" } ?? choice)
            if let mark {
                Image(systemName: mark.symbol).foregroundStyle(mark.tint)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }

    private func keyText(_ key: String) -> some View {
        Text(key).font(.callout.monospaced().weight(.semibold))
            .frame(width: 18)
            .accessibilityHidden(true)
    }

    /// Under UI test, the right choice is findable so tests can answer it.
    private func identifier(_ index: Int) -> String {
        #if DEBUG
            if UITestLibrary.isActive, index == asked.item.answerIndex {
                return "quiz-right-choice"
            }
        #endif
        return "quiz-choice-\(index + 1)"
    }
}

/// What an answered choice is marked with: the right answer, or the one
/// chosen in its place.
private enum ChoiceMark {
    case right
    case chosen

    /// The mark of choice `index` once `asked` is answered, if it has one.
    init?(of index: Int, in asked: QuizRun.Asked) {
        guard asked.outcome != nil else { return nil }
        if index == asked.item.answerIndex {
            self = .right
        } else if index == asked.choice {
            self = .chosen
        } else {
            return nil
        }
    }

    var symbol: String {
        switch self {
        case .right: "checkmark.circle.fill"
        case .chosen: "xmark.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .right: .success
        case .chosen: .red
        }
    }

    /// What VoiceOver says after the choice's words: the one chosen in
    /// the right one's place is said to be wrong, as its red cross shows.
    var words: String {
        switch self {
        case .right: "Right answer"
        case .chosen: "Your answer, not right"
        }
    }
}

/// Right or not, and why.
private struct Feedback: View {
    let question: QuizQuestion
    let outcome: QuizOutcome
    /// Plays the question's contrast, after a miss.
    let playContrast: () -> Void
    @State private var showsWhy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if outcome == .right {
                TintedIconLabel.success("Right").font(.headline)
                Disclosure("Why", isExpanded: $showsWhy) {
                    Text(question.explanation).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                TintedIconLabel(
                    title: "Not quite: it's \(question.answer)", systemImage: "xmark.circle.fill",
                    tint: .red
                )
                .font(.headline)
                Text(question.explanation).fixedSize(horizontal: false, vertical: true)
                if let contrast = question.contrast {
                    Button(contrast.title, systemImage: "speaker.wave.2", action: playContrast)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
    }
}

/// What goes with the prompt: a chord box, a chord's shape or other dots
/// on the neck, or a sound to play (again with Space).
struct QuizPresentationView: View {
    let presentation: QuizQuestion.Presentation
    let replay: () -> Void

    var body: some View {
        switch presentation {
        case .text:
            EmptyView()
        case .chordDiagram(let chord):
            ChordDiagramView(voicing: chord.voicing)
                .accessibilityElement()
                .accessibilityAddTraits(.isImage)
                .accessibilityLabel("Chord box: \(Self.describe(chord.voicing.frets))")
        case .chordOnNeck(let chord):
            FretboardView(
                notes: chord.voicing.dotsBesideTheBarres, muted: chord.voicing.mutedStrings,
                barres: chord.voicing.barres, summary: Self.summary(chord.voicing)
            )
            .frame(maxWidth: 620)
        case .fretboard(let notes):
            FretboardView(notes: notes, summary: Self.summary(notes))
                .frame(maxWidth: 620)
        case .sound:
            Button("Play Again", systemImage: "speaker.wave.2") { replay() }
                .keyboardShortcut(.space, modifiers: [])
        }
    }

    private static let strings = ["high E", "B", "G", "D", "A", "low E"]

    /// "Dots: low E string fret 3, A string fret 5", without naming notes.
    static func summary(_ notes: [FretNote]) -> String {
        "Neck with dots: "
            + notes.map { note in
                note.fret == 0
                    ? "open \(strings[note.string - 1]) string"
                    : "\(strings[note.string - 1]) string fret \(note.fret)"
            }
            .joined(separator: ", ")
    }

    /// "Neck with dots: low E string muted, A string fret 3, …": a chord's
    /// shape, every string from the low E.
    static func summary(_ voicing: Voicing) -> String {
        "Neck with dots: "
            + zip(strings.reversed(), voicing.frets).map { string, fret in
                switch fret {
                case nil: "\(string) string muted"
                case 0: "open \(string) string"
                case let fret?: "\(string) string fret \(fret)"
                }
            }
            .joined(separator: ", ")
    }

    /// "low E muted, A fret 3, D fret 2, G open, B fret 1, high E open".
    static func describe(_ frets: [Int?]) -> String {
        zip(strings.reversed(), frets).map { string, fret in
            switch fret {
            case nil: "\(string) muted"
            case 0: "\(string) open"
            case let fret?: "\(string) fret \(fret)"
            }
        }
        .joined(separator: ", ")
    }
}

#Preview("A question") {
    let quiz = QuizModel.preview()
    quiz.model.start()
    return QuizQuestionView(model: quiz.model)
        .frame(width: 712)
        .padding()
}

#Preview("Answered right") {
    let quiz = QuizModel.preview()
    quiz.model.start()
    quiz.model.previewAnswerRight()
    return QuizQuestionView(model: quiz.model)
        .frame(width: 712)
        .padding()
}

#Preview("Answered wrong") {
    let quiz = QuizModel.preview()
    quiz.model.start()
    quiz.model.previewAnswerWrong()
    return QuizQuestionView(model: quiz.model)
        .frame(width: 712)
        .padding()
}

#Preview("Dots on the neck to name") {
    QuizPresentationView(
        presentation: .fretboard([
            FretNote(string: 6, fret: 3, finger: nil), FretNote(string: 5, fret: 5, finger: nil),
        ]),
        replay: {}
    )
    .frame(width: 712)
    .padding()
}

#Preview("A chord's shape on the neck, a string muted") {
    QuizPresentationView(
        presentation: .chordOnNeck(
            ChordLibrary.all.first { $0.name == "C" && $0.shape == .open } ?? ChordLibrary.all[0]),
        replay: {}
    )
    .frame(width: 712)
    .padding()
}

#Preview("A chord's shape up the neck, from fret 5") {
    QuizPresentationView(
        presentation: .chordOnNeck(
            ChordLibrary.all.first {
                $0.shape == .aShape && ($0.voicing.frets.compactMap(\.self).min() ?? 0) > 5
            } ?? ChordLibrary.all[0]),
        replay: {}
    )
    .frame(width: 712)
    .padding()
}
