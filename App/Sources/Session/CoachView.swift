import Practice
import SwiftUI

/// Cold run, then clean in a row; help when it is not going well.
struct CoachView: View {
    /// The song step's player, which the help's suggestions act on.
    @FocusedValue(\.player) private var player
    let model: SessionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.coach.awaitsColdRun {
                Text("Cold run first: play it once before warming up on it.")
                HStack {
                    Button("It was clean") { model.record(.clean) }
                    Button("It wasn't") { model.record(.miss) }
                }
                .disabled(!model.canRecordRep)
            } else {
                Text(
                    model.coach.hasPassed
                        ? "Passed: \(model.coach.target) clean in a row." : "Clean in a row")
                HStack(spacing: 6) {
                    ForEach(0..<model.coach.target, id: \.self) { dot in
                        Image(systemName: dot < model.coach.streak ? "circle.fill" : "circle")
                            .foregroundStyle(dot < model.coach.streak ? .green : .secondary)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(model.coach.streak) of \(model.coach.target) clean in a row")
                .accessibilityAddTraits(.isStaticText)
                HStack {
                    Button("Clean") { model.record(.clean) }
                        .help("Clean (Return)")
                    Button("Miss") { model.record(.miss) }
                        .help("Miss (Delete)")
                }
                .disabled(!model.canRecordRep)
            }
            if let help = model.help {
                HelpCard(help: help, dismiss: model.dismissHelp) { suggestion in
                    model.take(suggestion)
                    // The song's player does what the suggestion says.
                    if let action = suggestion.action { player?.apply(action) }
                }
            } else {
                HStack {
                    Button("I'm stuck") { model.askForHelp(.stuck) }
                    Button("Feeling tense") { model.askForHelp(.tense) }
                }
                // Borderless, not link: these are actions, and a link tells
                // VoiceOver it goes somewhere.
                .buttonStyle(.borderless)
            }
        }
    }
}

private struct HelpCard: View {
    let help: SessionModel.Help
    let dismiss: () -> Void
    let take: (Suggestion) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(help.title).font(.headline)
            ForEach(help.suggestions, id: \.self) { suggestion in
                HStack(alignment: .firstTextBaseline) {
                    Text("• \(suggestion.text)")
                    Spacer()
                    if help.taken.contains(suggestion) {
                        Label("Trying It", systemImage: "checkmark").foregroundStyle(.green)
                    } else {
                        Button("I'll Try This") { take(suggestion) }
                            .accessibilityLabel("Try: \(suggestion.text)")
                    }
                }
            }
            Button("Got it", action: dismiss)
        }
        .padding(10)
        .background(.yellow.opacity(0.15), in: .rect(cornerRadius: 8))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(help.title)
    }
}
