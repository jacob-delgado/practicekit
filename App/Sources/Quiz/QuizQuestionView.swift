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
                        .foregroundStyle(.secondary)
                    RankBadge(rank: question.rank)
                    Text(question.topic.title).font(.caption).foregroundStyle(.secondary)
                    if asked.item.isReview {
                        Text("Review").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text(question.prompt).font(.title2.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                QuizPresentationView(presentation: question.presentation, replay: model.replay)
                Choices(model: model, asked: asked)
                if let outcome = asked.outcome {
                    Feedback(question: question, outcome: outcome)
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

/// The choices as buttons, keyed 1 to 4 (T and F for True/False); after
/// answering, the right one is marked, and a wrong pick too.
private struct Choices: View {
    let model: QuizModel
    let asked: QuizModel.Asked

    var body: some View {
        let isTrueFalse = asked.item.question.format == .trueFalse
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(asked.item.choices.enumerated()), id: \.offset) { index, choice in
                let key = isTrueFalse ? (index == 0 ? "T" : "F") : "\(index + 1)"
                if asked.outcome == nil {
                    Button {
                        model.answer(index)
                    } label: {
                        row(key, choice, index)
                    }
                    .buttonStyle(.bordered)
                    .keyboardShortcut(KeyEquivalent(Character(key.lowercased())), modifiers: [])
                    .accessibilityLabel(choice)
                    .accessibilityHint("Key \(key)")
                    .accessibilityIdentifier(identifier(index))
                } else {
                    // Answered, the choices stay as readable as before: a
                    // disabled button would dim them below the contrast
                    // text needs. The model takes one answer only.
                    row(key, choice, index)
                        .padding(.horizontal, 8)
                        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 6))
                        .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func row(_ key: String, _ choice: String, _ index: Int) -> some View {
        HStack(spacing: 10) {
            Text(key).font(.callout.monospaced().weight(.semibold)).foregroundStyle(.secondary)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(choice).frame(maxWidth: .infinity, alignment: .leading)
            mark(index)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private func mark(_ index: Int) -> some View {
        if asked.outcome != nil {
            if index == asked.item.answerIndex {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    .accessibilityLabel("Right answer")
            } else if index == asked.choice {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                    .accessibilityLabel("Your answer")
            }
        }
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

/// Right or not, and why.
private struct Feedback: View {
    let question: QuizQuestion
    let outcome: QuizOutcome
    @State private var showsWhy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if outcome == .right {
                Label("Right", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    .font(.headline)
                DisclosureGroup("Why", isExpanded: $showsWhy) {
                    Text(question.explanation).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Label("Not quite: it's \(question.answer)", systemImage: "xmark.circle.fill")
                    .foregroundStyle(.red).font(.headline)
                Text(question.explanation).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
    }
}

/// What goes with the prompt: a chord box, dots on the neck, or a sound
/// to play (again with Space).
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
        case .fretboard(let notes):
            FretboardView(notes: notes, frets: Self.frets(for: notes), summary: Self.summary(notes))
                .frame(maxWidth: 620)
        case .sound:
            Button("Play Again", systemImage: "speaker.wave.2") { replay() }
                .keyboardShortcut(.space, modifiers: [])
        }
    }

    /// Enough of the neck to show every dot with a fret or two around it.
    static func frets(for notes: [FretNote]) -> ClosedRange<Int> {
        let pressed = notes.map(\.fret).filter { $0 > 0 }
        let top = max((pressed.max() ?? 0) + 1, 5)
        if notes.contains(where: { $0.fret == 0 }) || (pressed.min() ?? 0) <= 2 { return 0...top }
        let bottom = max((pressed.min() ?? 1) - 2, 0)
        return bottom...max(top, bottom + 5)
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
