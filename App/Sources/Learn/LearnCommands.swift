import SwiftUI
import Theory

extension FocusedValues {
    /// The window in front's Theory page, for View › Keys and Modes.
    @Entry var theory: LearnModel?
}

/// View › Keys and View › Modes: the Theory page's two views, as its
/// toolbar's switch chooses them, and the Cards menu: the flash card's
/// buttons and their keys (HIG: "The menu bar").
struct LearnCommands: Commands {
    @FocusedValue(\.theory) private var theory
    @FocusedValue(\.session) private var session

    var body: some Commands {
        CommandMenu("Cards") {
            // One Return item named for what it does now, as the card's
            // one Return button is.
            Button(returnTitle) { pressReturn() }
                .keyboardShortcut(.return, modifiers: [])
                .disabled(!keysAreTheCards || !canPressReturn)
            Button("Not Yet") {
                guard let theory, let card = theory.currentCard else { return }
                theory.answer(card, knewIt: false)
            }
            .keyboardShortcut(.delete, modifiers: [])
            .disabled(!keysAreTheCards || theory?.isShowingAnswer != true)
            Divider()
            Button("Play the Sound") { theory?.playCard() }
                .disabled(theory?.currentCard == nil)
        }
        CommandGroup(after: .toolbar) {
            Picker(
                "Theory",
                selection: Binding(
                    get: { theory?.showing ?? .keys }, set: { theory?.show($0) })
            ) {
                ForEach(LearnModel.Showing.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            .disabled(theory == nil)
            Divider()
        }
    }
}

extension LearnCommands {
    /// Return and Delete are a session's Clean and Miss while it counts
    /// runs, as on the card.
    private var keysAreTheCards: Bool {
        theory != nil && session?.canRecordRep != true
    }

    private var returnTitle: String {
        guard let theory, theory.currentCard != nil else { return "Learn New Cards" }
        return theory.isShowingAnswer ? "I Knew It" : "Show Answer"
    }

    private var canPressReturn: Bool {
        guard let theory else { return false }
        return theory.currentCard != nil || theory.deck == .due
    }

    private func pressReturn() {
        guard let theory else { return }
        guard let card = theory.currentCard else {
            theory.deck = .shown
            return
        }
        if theory.isShowingAnswer {
            theory.answer(card, knewIt: true)
        } else {
            theory.showAnswer()
        }
    }
}

extension TheoryLesson.Chapter {
    /// Its name, on the page's switch, in the View menu and over its
    /// lessons.
    var title: String {
        switch self {
        case .keys: "Keys"
        case .modes: "Modes"
        }
    }
}
