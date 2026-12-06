import SwiftUI

/// One flash card: question, Play the Sound, then the answer and whether
/// you knew it. Return shows the answer and then means I Knew It; Delete
/// means Not Yet.
struct FlashCard: View {
    @Bindable var model: LearnModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Deck", selection: $model.deck) {
                ForEach(LearnModel.Deck.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if let card = model.currentCard {
                Text("\(card.deck.rawValue), box \(model.box(of: card))")
                    .font(.caption).foregroundStyle(.secondary)
                Text(card.prompt).font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Button("Play the Sound", systemImage: "speaker.wave.2") { model.playCard() }
                if model.isShowingAnswer {
                    Text(card.answer).font(.title2.weight(.bold))
                    HStack {
                        Button("Not Yet") { model.answer(knewIt: false) }
                            .keyboardShortcut(.delete, modifiers: [])
                        Button("I Knew It") { model.answer(knewIt: true) }
                            .keyboardShortcut(.defaultAction)
                    }
                } else {
                    Button("Show Answer") { model.showAnswer() }
                        .keyboardShortcut(.defaultAction)
                }
            } else {
                Text(
                    model.deck == .due
                        ? "Nothing is due. Choose This Key or Fretboard to learn new cards."
                        : "No cards here yet."
                )
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Flash card")
    }
}

#Preview("A card") {
    FlashCard(model: LearnModel(journal: nil, silent: true))
        .frame(width: 280)
        .padding()
}
