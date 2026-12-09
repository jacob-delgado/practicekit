import Journal
import SwiftUI

/// How hard a session, a song or a lesson felt, asked with a question:
/// Too Hard, About Right or Too Easy as segments, and what about right
/// means. Words only: a segment shows a word or a symbol, not both, and the
/// word says it plainly; the journal shows each rating's gauge.
struct FeelingChoice: View {
    let question: String
    @Binding var choice: PracticeSession.Feeling?
    /// What about right means for what is rated.
    var aboutRightMeans = PracticeSession.Feeling.aboutRightMeans
    /// What the choice means for next time, once one is picked.
    var next: String?

    /// The question close above its choices, apart from what is around
    /// it; under them what about right means, that picking one is
    /// optional until one is, and then what it means for next time.
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(question).font(.headline)
                .fixedSize(horizontal: false, vertical: true)
            Picker(question, selection: $choice) {
                ForEach(PracticeSession.Feeling.allCases, id: \.self) { option in
                    Text(option.word).tag(Optional(option))
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            Text(aboutRightMeans + (choice == nil ? " Skip it if you like." : ""))
                .fixedSize(horizontal: false, vertical: true)
            if let next {
                Text(next).fontWeight(.semibold)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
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

    /// What about right means for a lesson: stretched, not lost.
    static let aboutRightLessonMeans =
        "About right is new things to work on that you could start playing in the lesson."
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
        FeelingChoice(question: "How did Harbor Road feel at 80 BPM?", choice: $choice)
    }
    .padding()
    .frame(width: 420, alignment: .leading)
}

#Preview("Too Hard chosen, with the tempo for next time") {
    @Previewable @State var choice: PracticeSession.Feeling? = .tooHard
    VStack(alignment: .leading, spacing: 8) {
        FeelingChoice(
            question: "How did Harbor Road feel at 80 BPM?", choice: $choice,
            next: "Next time, start at 71 BPM.")
    }
    .padding()
    .frame(width: 420, alignment: .leading)
}

#Preview("A lesson's rating, none chosen yet") {
    @Previewable @State var choice: PracticeSession.Feeling?
    FeelingChoice(
        question: "How was the lesson?", choice: $choice,
        aboutRightMeans: PracticeSession.Feeling.aboutRightLessonMeans
    )
    .padding()
    .frame(width: 420, alignment: .leading)
}
