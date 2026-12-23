import Practice
import SwiftUI
import Theory

extension FocusedValues {
    /// The window in front's Theory page, for View › Keys and Modes.
    @Entry var theory: LearnModel?
    /// The Theory page's sounds, for the Playback menu's Space.
    @Entry var scaleListener: ScaleListener?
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
            // one Return button is. The items stay for the pointer while
            // a session takes their keys.
            Button(returnTitle) {
                guard !Self.isSheetInFront else { return }
                pressReturn()
            }
            .keyboardShortcut(keys.takesReturn ? KeyboardShortcut(.return, modifiers: []) : nil)
            .disabled(!canPressReturn)
            Button("Not Yet") {
                guard !Self.isSheetInFront else { return }
                theory?.answer(knewIt: false)
            }
            .keyboardShortcut(keys.takesDelete ? KeyboardShortcut(.delete, modifiers: []) : nil)
            .disabled(theory?.isShowingAnswer != true)
            Divider()
            // A key for hearing it again with both hands on the guitar.
            Button("Play the Sound") { theory?.playCard() }
                .keyboardShortcut("p", modifiers: [])
                .disabled(theory?.deal.face.card == nil)
        }
        CommandGroup(after: .toolbar) {
            Picker(
                "Theory",
                selection: Binding(
                    get: { theory?.showing ?? .keys }, set: { theory?.showView($0) })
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

/// Which of Return and Delete the flash card takes: each one a session in
/// the window doesn't, as Clean and Miss or a review's answers, as the
/// Session menu decides.
struct CardKeys {
    /// Whether Return shows the answer, says I Knew It, or learns new cards.
    let takesReturn: Bool
    /// Whether Delete says Not Yet.
    let takesDelete: Bool

    /// The keys the card takes beside `session`, the window's.
    @MainActor
    init(beside session: SessionModel?) {
        takesReturn = session?.canMark(.clean) != true
        takesDelete = session?.canMark(.miss) != true
    }
}

extension LearnCommands {
    private var keys: CardKeys { CardKeys(beside: session) }

    /// A key a sheet has no use for passes on to the menu, which mustn't
    /// answer a card behind it.
    private static var isSheetInFront: Bool { SheetInFront.isShowingNow }

    private var returnTitle: String {
        switch theory?.deal.face {
        case .answer: "I Knew It"
        case .empty: theory?.newCardsTitle ?? "Show Answer"
        case .allAsked: "Go Again"
        case .unread: "Try Again"
        case .question, nil: "Show Answer"
        }
    }

    private var canPressReturn: Bool {
        switch theory?.deal.face {
        case .question, .answer, .unread, .allAsked: true
        case .empty: theory?.deck == .due
        case nil: false
        }
    }

    private func pressReturn() {
        guard let theory else { return }
        switch theory.deal.face {
        case .answer: theory.answer(knewIt: true)
        case .question: theory.showAnswer()
        case .empty: theory.deck = theory.newCardsDeck
        case .allAsked: theory.dealAgain()
        case .unread: theory.readCardsAgain()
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
