import Journal
import SwiftUI

/// How hard a session, a song or a lesson felt, asked with a question:
/// Too Hard, About Right or Too Easy, and what about right means.
struct FeelingChoice: View {
    let question: String
    /// What is rated, for VoiceOver: "About Right: the session".
    let subject: String
    @Binding var choice: PracticeSession.Feeling?

    var body: some View {
        Text(question).font(.headline)
            .fixedSize(horizontal: false, vertical: true)
        HStack(spacing: 16) {
            ForEach(PracticeSession.Feeling.allCases, id: \.self) { option in
                FeelingButton(feeling: option, isChosen: choice == option, subject: subject) {
                    choice = option
                }
            }
        }
        Text(PracticeSession.Feeling.aboutRightMeans)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Too Hard, About Right or Too Easy: a word and a gauge of its own, in
/// one neutral color, since hard isn't bad.
struct FeelingButton: View {
    let feeling: PracticeSession.Feeling
    let isChosen: Bool
    /// What is rated, read after the word; empty when there is one question.
    var subject = ""
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 4) {
                FeelingSymbol(feeling: feeling)
                    .font(.system(size: 30))
                Text(feeling.word)
            }
            .padding(8)
            .background(
                isChosen ? Color.accentColor.opacity(0.2) : .clear, in: .rect(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            subject.isEmpty ? feeling.word : "\(feeling.word): \(subject)"
        )
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

extension PracticeSession.Feeling {
    /// How hard it felt, in a word: "Too Hard", "About Right", "Too Easy".
    var word: String {
        switch self {
        case .tooHard: "Too Hard"
        case .aboutRight: "About Right"
        case .tooEasy: "Too Easy"
        }
    }

    /// The word as it reads inside a sentence: "Felt about right."
    var wordInSentence: String { word.lowercased() }

    /// What to aim for, said under the choice: hard is where practice
    /// works, so about right isn't easy.
    static let aboutRightMeans = "About right is hard but doable: some runs clean, some not."
}

/// A gauge whose needle says how hard it felt, low for too easy and high
/// for too hard: a shape for each, in the text's color, so no color says
/// it alone and none reads as good or bad.
struct FeelingSymbol: View {
    let feeling: PracticeSession.Feeling

    var body: some View {
        Image(systemName: Self.symbol(feeling))
            .accessibilityHidden(true)
    }

    private static func symbol(_ feeling: PracticeSession.Feeling) -> String {
        switch feeling {
        case .tooHard: "gauge.with.dots.needle.100percent"
        case .aboutRight: "gauge.with.dots.needle.50percent"
        case .tooEasy: "gauge.with.dots.needle.0percent"
        }
    }
}

#Preview("A session's rating, About Right chosen") {
    @Previewable @State var choice: PracticeSession.Feeling? = .aboutRight
    VStack(alignment: .leading, spacing: 8) {
        FeelingChoice(
            question: "How did Harbor Road feel at 80 BPM?", subject: "Harbor Road",
            choice: $choice)
    }
    .padding()
    .frame(width: 420, alignment: .leading)
}
