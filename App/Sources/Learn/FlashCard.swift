import Practice
import SwiftUI
import Theory

/// One flash card: question, Play the Sound, then the answer and whether
/// you knew it. Return shows the answer and then means I Knew It; Delete
/// means Not Yet, unless a session in this window is counting runs, when
/// they are Clean and Miss.
struct FlashCard: View {
    @Bindable var model: LearnModel
    @FocusedValue(\.session) private var session

    /// Return and Delete are the Session menu's while this window's
    /// session takes them, so the card gives each up and its buttons are
    /// clicked. The Metronome's trainer takes them only in its own window,
    /// where no card is.
    private var keys: CardKeys { CardKeys(beside: session) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // The decks side by side when they fit the card, else a list.
            ViewThatFits(in: .horizontal) {
                deckPicker.pickerStyle(.segmented).fixedSize()
                deckPicker.pickerStyle(.radioGroup)
            }
            if let card = model.answerShown ?? model.currentCard {
                Text("\(howOften(card)) · \(card.deck.rawValue)")
                    .font(.caption)
                Text(card.prompt).font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Button("Play the Sound", systemImage: "speaker.wave.2") { model.playCard() }
                if model.isShowingAnswer {
                    Text(card.answer).font(.title2.weight(.bold))
                    HStack {
                        Button("Not Yet") { model.answer(knewIt: false) }
                            .keyboardShortcut(
                                keys.takesDelete ? KeyboardShortcut(.delete, modifiers: []) : nil)
                        Button("I Knew It") { model.answer(knewIt: true) }
                            .keyboardShortcut(keys.takesReturn ? .defaultAction : nil)
                    }
                } else {
                    Button("Show Answer") { model.showAnswer() }
                        .keyboardShortcut(keys.takesReturn ? .defaultAction : nil)
                }
            } else if model.deck == .due {
                // A way on, not only a sentence: the deck about the page.
                Text(
                    "Nothing is due. Learn new cards about the \(shownKind) a fifth up, or choose \(newCardDecks)."
                )
                .fixedSize(horizontal: false, vertical: true)
                Button("Learn New Cards") { model.deck = .shown }
                    .keyboardShortcut(keys.takesReturn ? .defaultAction : nil)
            } else {
                Text("No cards here yet.")
            }
        }
        .padding(14)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Flash card")
    }

    /// "New card" for a card not yet answered, else how often it comes
    /// back: "Every 3 days", not a box number. First, over the card's
    /// deck, as "What makes each mode: new" read as the deck being new.
    private func howOften(_ card: Card) -> String {
        model.isNew(card) ? "New card" : Leitner.howOften(box: model.box(of: card))
    }

    /// What A Fifth Up asks about: the page's key, or its mode.
    private var shownKind: String { model.showing == .keys ? "key" : "mode" }

    /// The other decks that hold new cards: "Which Mode, Fretboard or
    /// Intervals".
    private var newCardDecks: String {
        LearnModel.Deck.allCases.filter { ![.due, .shown].contains($0) }
            .map { model.title(of: $0) }
            .formatted(.list(type: .or))
    }

    private var deckPicker: some View {
        Picker("Deck", selection: $model.deck) {
            ForEach(LearnModel.Deck.allCases) { Text(model.title(of: $0)).tag($0) }
        }
        .labelsHidden()
    }
}

/// The card at the width the page gives it, showing `deck`, its answer
/// shown when `answered`.
@MainActor
private func cardPreview(_ deck: LearnModel.Deck, answered: Bool = false) -> some View {
    let model = LearnModel.preview()
    model.deck = deck
    if answered { model.showAnswer() }
    return FlashCard(model: model)
        .frame(width: 280)
        .padding()
}

#Preview("Nothing due") {
    cardPreview(.due)
}

#Preview("A fifth up: a question") {
    cardPreview(.shown)
}

#Preview("A fifth up: the answer shown") {
    cardPreview(.shown, answered: true)
}

#Preview("A fifth up: the answer shown, dark") {
    cardPreview(.shown, answered: true)
        .preferredColorScheme(.dark)
}

#Preview("Which Mode: a question") {
    cardPreview(.modes)
}

#Preview("Fretboard: the answer shown") {
    cardPreview(.fretboard, answered: true)
}
