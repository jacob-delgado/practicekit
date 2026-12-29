import Journal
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
    /// Where VoiceOver goes as the card turns: the answer Show Answer
    /// brings, or the prompt an answer brings, so its focus never stays on
    /// a button that's gone.
    @AccessibilityFocusState private var focus: Focus?

    private enum Focus: Hashable { case prompt, answer }

    /// Return and Delete are the Session menu's while this window's
    /// session takes them, so the card gives each up and its buttons are
    /// clicked. The Metronome's trainer takes them only in its own window,
    /// where no card is.
    private var keys: CardKeys { CardKeys(beside: session) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Flash Cards").font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            // The decks side by side when they fit the card, else a list.
            ViewThatFits(in: .horizontal) {
                deckPicker.pickerStyle(.segmented).fixedSize()
                deckPicker.pickerStyle(.radioGroup)
            }
            if let learned = model.deckLearned {
                Text(learned).font(.callout)
                    .accessibilityLabel(Spelling.spoken(learned))
            }
            if let spelling = model.fifthUpSpelling {
                Text(spelling).font(.callout).fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(Spelling.spoken(spelling))
            }
            // The card on its panel, the decks above it on the page's own
            // background, where their circles show.
            VStack(alignment: .leading, spacing: 10) { content }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 10))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Flash card")
        .onChange(of: model.cardMoves) {
            focus = model.isShowingAnswer ? .answer : .prompt
        }
    }

    @ViewBuilder private var content: some View {
        switch model.deal.face {
        case .question(let card):
            question(card)
            Button("Show Answer") { model.showAnswer() }
                .keyboardShortcut(keys.takesReturn ? .defaultAction : nil)
                .keyHint(keys.returnKey, naming: "Show Answer")
        case .answer(let card):
            question(card)
            // Each read as words, as VoiceOver says "♯" as a sign's name.
            Text(card.answer).font(.title2.weight(.bold))
                .accessibilityLabel(Spelling.spoken(card.answer))
                .accessibilityFocused($focus, equals: .answer)
            if let explanation = card.explanation {
                Text(explanation).fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(Spelling.spoken(explanation))
            }
            // The keys named where they fit, as symbols where they don't,
            // else one pair under the other.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 20) { answers(.named) }
                HStack(spacing: 20) { answers(.symbolOnly) }
                VStack(alignment: .leading) { answers(.named) }
            }
        case .empty where model.deck == .due:
            // A way on, not only a sentence: to the cards that wait first.
            Text(nothingDue).fixedSize(horizontal: false, vertical: true)
                .accessibilityFocused($focus, equals: .prompt)
            if let comingBack {
                Text(comingBack)
            }
            // One above the other: side by side, the card's width cuts
            // Choose Another Key short.
            VStack(alignment: .leading) {
                Button(model.dueWayOnTitle) { model.takeDueWayOn() }
                    .keyboardShortcut(keys.takesReturn ? .defaultAction : nil)
                    .keyHint(keys.returnKey, naming: model.dueWayOnTitle)
                if model.anotherPageTitle != nil {
                    Button(model.newCardsTitle) { model.deck = model.newCardsDeck }
                }
            }
        case .empty:
            Text("No cards here yet.")
                .accessibilityFocused($focus, equals: .prompt)
        case .allAsked(let count):
            // A place to stop, as a deck that started again never said
            // it was done.
            Text(allAsked(count)).fixedSize(horizontal: false, vertical: true)
                .accessibilityFocused($focus, equals: .prompt)
            Button("Go Again") { model.dealAgain() }
                .keyboardShortcut(keys.takesReturn ? .defaultAction : nil)
                .keyHint(keys.returnKey, naming: "Go Again")
        case .unread:
            // Not an empty deck, which would say nothing is due.
            TintedIconLabel.problem(
                "Your flash cards couldn't be read, so none can be asked until they are.")
            Button("Try Again") { model.readCardsAgain() }
                .keyboardShortcut(keys.takesReturn ? .defaultAction : nil)
                .keyHint(keys.returnKey, naming: "Try Again")
        }
    }

    /// The card's question, where it stands in the deck, and its sound to
    /// play.
    @ViewBuilder
    private func question(_ card: Card) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("\(howOften(card)) · \(card.deck.rawValue)")
            Spacer()
            if let place = model.deal.place {
                Text("\(place.number) of \(place.count)").monospacedDigit()
                    .accessibilityLabel("Card \(place.number) of \(place.count)")
            }
        }
        .font(.caption)
        Text(card.prompt).font(.title3.weight(.semibold))
            .accessibilityLabel(Spelling.spoken(card.prompt))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityFocused($focus, equals: .prompt)
        // After the prompt, where VoiceOver goes as a card comes, so it's
        // read next rather than passed.
        if let advice = model.deckAdvice {
            Text(advice).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
        // P is the Cards menu's, which always plays the card's sound.
        Button("Play the Sound", systemImage: "speaker.wave.2") { model.playCard() }
            .keyHint(.letterP, naming: "Play the Sound", style: .symbolOnly)
    }

    /// Not Yet and I Knew It, each with its key, `style` saying how much
    /// of it shows.
    @ViewBuilder
    private func answers(_ style: KeyCap.Style) -> some View {
        Button("Not Yet") { model.answer(knewIt: false) }
            .keyboardShortcut(keys.takesDelete ? KeyboardShortcut(.delete, modifiers: []) : nil)
            .keyHint(keys.deleteKey, naming: "Not Yet", style: style)
        Button("I Knew It") { model.answer(knewIt: true) }
            .keyboardShortcut(keys.takesReturn ? .defaultAction : nil)
            .keyHint(keys.returnKey, naming: "I Knew It", style: style)
    }

    /// The deck's end: "That's all 12 Intervals cards, each asked once.
    /// Go again, or choose another deck above."
    private func allAsked(_ count: Int) -> String {
        let deck = model.title(of: model.deck)
        let all = count == 1 ? "That's the 1 \(deck) card" : "That's all \(count) \(deck) cards"
        return "\(all), each asked once. Go again, or choose another deck above."
    }

    /// Where to start: the low E string for someone who has answered no
    /// card, the key or mode a fifth up for someone caught up, after the
    /// cards that wait for the page to turn.
    private var nothingDue: String {
        guard model.newCardsDeck == .fifthUp else {
            return
                "You haven't learned any cards yet. Start with the notes on the low E string, where G, E and Em have their root."
        }
        let newCards = "new cards about \(model.fifthUpSaid), or choose another deck above."
        guard let waiting else { return "No cards are due. Learn \(newCards)" }
        return "\(waiting) Or learn \(newCards)"
    }

    /// When caught up, how many cards come back tomorrow: "6 cards come
    /// back tomorrow."; nil for someone who has answered none, or with
    /// none coming.
    private var comingBack: String? {
        let count = model.dueTomorrow
        guard model.newCardsDeck == .fifthUp, count > 0 else { return nil }
        return count == 1 ? "1 card comes back tomorrow." : "\(count) cards come back tomorrow."
    }

    /// The cards due that wait for the page to turn, as this page shows
    /// their answers: "1 due card waits: this page shows its answer.
    /// Choose another key on the circle to see it." Not "about G major":
    /// beside G major, "What is the IV chord in D major?" waits too, as G
    /// is its answer.
    private var waiting: String? {
        let count = model.dueHeldBack
        guard count > 0 else { return nil }
        let other = model.showing == .keys ? "another key on the circle" : "another mode"
        return count == 1
            ? "1 due card waits: this page shows its answer. Choose \(other) to see it."
            : "\(count) due cards wait: this page shows their answers. Choose \(other) to see them."
    }

    /// "New card" for a card not yet answered, else how often it comes
    /// back: "Every 3 days", not a box number. First, over the card's
    /// deck, as "What makes each mode: new" read as the deck being new.
    private func howOften(_ card: Card) -> String {
        model.isNew(card) ? "New card" : Leitner.howOften(box: model.box(of: card))
    }

    private var deckPicker: some View {
        Picker("Deck", selection: $model.deck) {
            ForEach(CardDeck.allCases) { Text(model.title(of: $0)).tag($0) }
        }
        .labelsHidden()
    }
}

extension CardKeys {
    /// The key beside a button Return presses, while the card takes it.
    fileprivate var returnKey: CardKey? { takesReturn ? .returnKey : nil }
    /// The key beside Not Yet, while the card takes Delete.
    fileprivate var deleteKey: CardKey? { takesDelete ? .delete : nil }
}

extension View {
    /// The button with `key`, the key that presses it, beside it as the
    /// keyboard marks it and named in its help tag, "I Knew It (Return)",
    /// so a person learns the key without opening the Cards menu; the
    /// button alone, with no help tag, while the card gives the key up.
    /// The cap is hidden from VoiceOver, which says the help tag.
    @ViewBuilder
    fileprivate func keyHint(
        _ key: CardKey?, naming title: String, style: KeyCap.Style = .named
    ) -> some View {
        if let key {
            HStack(spacing: 4) {
                help(key.help(naming: title))
                KeyCap(symbol: key.symbol, key: key.name, style: style)
            }
        } else {
            self
        }
    }
}

/// The card at the width the page gives it, showing `deck`, its answer
/// shown when `answered`.
@MainActor
private func cardPreview(_ deck: CardDeck, answered: Bool = false) -> some View {
    let model = LearnModel.preview()
    model.deck = deck
    if answered { model.showAnswer() }
    return FlashCard(model: model)
        .frame(width: 280)
        .padding()
}

/// The Due deck holding `card`, answered right yesterday in the first
/// box, which comes back every day: due again today, beside G major.
@MainActor
private func dueCardPreview(_ card: Card? = Cards.all.first) -> some View {
    let library = PreviewLibrary.empty()
    let journal = library.journal
    if let person = library.person, let card {
        let yesterday = Date.now.addingTimeInterval(-24 * 60 * 60)
        library.problems.attempt(.notSaved("the card's review")) {
            try journal.review(card: card.id, wasRight: true, box: 1, for: person, at: yesterday)
        }
    }
    let model = LearnModel(
        for: library.person, journal: library.journal, problems: library.problems.owned(by: nil),
        silent: true,
        preferences: PreferencesModel())
    model.refresh()
    model.deck = .due
    return FlashCard(model: model)
        .frame(width: 280)
        .padding()
}

#Preview("Nothing due") {
    cardPreview(.due)
}

#Preview("Cards that couldn't be read") {
    FlashCard(model: .previewCardsUnread())
        .frame(width: 280)
        .padding()
}

#Preview("Due: a card from yesterday") {
    dueCardPreview()
}

#Preview("Due: a card about G major, waiting beside it") {
    dueCardPreview(Cards.all.first { $0.id == "keySignatures-G major" })
}

#Preview("Due: nothing due beside E minor") {
    let library = PreviewLibrary.empty()
    if let person = library.person, let card = Cards.all.first {
        library.problems.attempt(.notSaved("the card's review")) {
            try library.journal.review(
                card: card.id, wasRight: true, box: 1, for: person, at: .now)
        }
    }
    let model = LearnModel(
        for: library.person, journal: library.journal, problems: library.problems.owned(by: nil),
        silent: true,
        preferences: PreferencesModel())
    model.refresh()
    model.choose(Key(PitchClass(7)), on: .relativeMinor)
    model.deck = .due
    return FlashCard(model: model)
        .frame(width: 280)
        .padding()
}

#Preview("A fifth up: a question") {
    cardPreview(.fifthUp)
}

#Preview("A fifth up beside C♭ major: how its cards write G♭") {
    let model = LearnModel.preview()
    if let cFlat = Key(named: "C♭") { model.choose(cFlat, on: .major) }
    model.deck = .fifthUp
    return FlashCard(model: model)
        .frame(width: 280)
        .padding()
}

#Preview("A fifth up: the answer shown") {
    cardPreview(.fifthUp, answered: true)
}

#Preview("A fifth up: the answer shown, dark") {
    cardPreview(.fifthUp, answered: true)
        .preferredColorScheme(.dark)
}

#Preview("A fifth up: all asked") {
    let model = LearnModel.preview()
    model.deck = .fifthUp
    // No person, so no answer is saved: each turns to the next.
    while case .question = model.deal.face {
        model.showAnswer()
        model.answer(knewIt: true)
    }
    return FlashCard(model: model)
        .frame(width: 280)
        .padding()
}

// The smallest deck: A Fifth Up beside G Ionian, D Ionian's two cards.
#Preview("A fifth up: the smallest deck's end") {
    let model = LearnModel.preview()
    model.showView(.modes)
    model.choose(ModalScale(home: PitchClass(7), mode: .ionian))
    model.deck = .fifthUp
    while case .question = model.deal.face {
        model.showAnswer()
        model.answer(knewIt: true)
    }
    return FlashCard(model: model)
        .frame(width: 280)
        .padding()
}

#Preview("Which Mode: a question") {
    cardPreview(.modes)
}

#Preview("Which Mode: the answer shown") {
    cardPreview(.modes, answered: true)
}

#Preview("Fretboard: the answer shown") {
    cardPreview(.fretboard, answered: true)
}
