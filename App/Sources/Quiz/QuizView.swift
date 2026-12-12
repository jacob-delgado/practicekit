import AppKit
import Journal
import Quiz
import SwiftUI

/// Learn → Daily Quiz: ten questions once a day. Leaving the row, the
/// window or the app, switching person, or the Mac sleeping ends the quiz
/// for the day; what wasn't answered counts as wrong.
struct QuizView: View {
    let model: QuizModel
    let person: Person?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Daily Quiz").font(.system(.largeTitle, design: .serif, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                switch model.phase {
                case .ready: QuizStart(model: model)
                case .asking: QuizQuestionView(model: model)
                case .done(let result): QuizResults(model: model, result: result)
                }
            }
            .padding(24)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        // Before the first frame, not after it as a task would: otherwise the
        // Start screen shows for a moment before today's results replace it.
        .onAppear { model.refresh(for: person) }
        .onChange(of: person?.id) {
            model.leave()
            model.refresh(for: person)
        }
        .onDisappear { model.leave() }
        .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)
        ) { _ in
            model.leave()
        }
        .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
        ) { _ in
            model.leave()
        }
        .onReceive(
            NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)
        ) { _ in
            model.leave()
        }
    }
}

/// Before today's quiz: each topic's rank, the streak, and Start.
private struct QuizStart: View {
    let model: QuizModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(
                "Ten questions on the fretboard, keys, the circle of fifths, chords and your ear. They get harder as you get them right and easier when you miss, and older ones come back so they stick."
            )
            .fixedSize(horizontal: false, vertical: true)
            Text(
                "You get one go a day. Leaving the quiz before the end finishes it for today, and any question you haven't answered counts as missed."
            )
            .fixedSize(horizontal: false, vertical: true)
            TopicRanks(standings: model.standings)
            let streak = model.summary.streak
            if streak.current > 0 {
                Label(
                    "Quiz streak: ^[\(streak.current) day](inflect: true). Missing one day a week won't break it.",
                    systemImage: "flame")
            }
            Button("Start Today's Quiz") { model.start() }
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
        }
    }
}

/// Each topic's rank and rating, in a row of badges.
struct TopicRanks: View {
    let standings: [QuizTopic: QuizStanding]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), alignment: .leading)], spacing: 8) {
            ForEach(QuizTopic.allCases, id: \.self) { topic in
                let standing = standings[topic] ?? .start
                VStack(alignment: .leading, spacing: 2) {
                    Text(topic.title).font(.subheadline.weight(.semibold))
                    RankBadge(rank: standing.rank)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rank in each topic")
    }
}

/// A rank, as a small colored capsule.
struct RankBadge: View {
    /// What has the rank: the player, or a question, whose badge says so,
    /// as "Beginner" alone reads as the player's level.
    enum Holder {
        case player
        case question
    }

    let rank: QuizRank
    var holder = Holder.player

    var body: some View {
        Text(holder == .question ? "\(rank.title) question" : rank.title)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(.tint.opacity(0.08 + 0.06 * Double(rank.rawValue)), in: .capsule)
    }
}

#Preview("A person's first quiz") {
    let quiz = QuizModel.preview()
    return QuizView(model: quiz.model, person: quiz.person)
        .frame(width: 960, height: 760)
}

#Preview("Ready, two weeks in") {
    let quiz = QuizModel.preview(pastDays: 14)
    return QuizView(model: quiz.model, person: quiz.person)
        .frame(width: 960, height: 760)
}

#Preview("A question") {
    let quiz = QuizModel.preview(pastDays: 14)
    quiz.model.start()
    return QuizView(model: quiz.model, person: quiz.person)
        .frame(width: 960, height: 760)
}

#Preview("Today's results") {
    let quiz = QuizModel.preview(pastDays: 14)
    quiz.model.start()
    quiz.model.previewFinish()
    return QuizView(model: quiz.model, person: quiz.person)
        .frame(width: 960, height: 760)
}

#Preview("Ready, two weeks in, dark") {
    let quiz = QuizModel.preview(pastDays: 14)
    return QuizView(model: quiz.model, person: quiz.person)
        .frame(width: 960, height: 760)
        .preferredColorScheme(.dark)
}
