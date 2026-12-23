import SwiftUI

extension FocusedValues {
    /// The answers the question in the window in front takes by key, for
    /// the Answer menu.
    @Entry var answers: AnswerKeys?
}

/// A question's answers, each with the plain key that gives it, for a hand
/// on the guitar: the Daily Quiz's choices, 1 to 4 or T and F, and a
/// mode's ear check, 1 and 2, as the quiz keys them.
struct AnswerKeys {
    /// One answer: its key, its name in the menu, and giving it.
    struct Answer {
        let key: Character
        let title: String
        let give: @MainActor () -> Void
    }

    let answers: [Answer]

    /// The answer `key` gives, if the question takes it.
    func answer(keyed key: Character) -> Answer? { answers.first { $0.key == key } }
}

/// The Answer menu: the keys a question's answer buttons go by, so each is
/// in the menu bar (HIG: "The menu bar"). Each item keeps its place,
/// dimmed, while no question in front takes its key, so the menu keeps its
/// shape, and a key it doesn't take reaches the window, as a digit opens a
/// tempo field.
struct AnswerCommands: Commands {
    @FocusedValue(\.answers) private var answers

    var body: some Commands {
        CommandMenu("Answer") {
            ForEach(Self.slots, id: \.key) { slot in
                let answer = answers?.answer(keyed: slot.key)
                Button(answer?.title ?? slot.title) {
                    // A key a sheet has no use for passes on to the menu,
                    // which mustn't answer the question behind it.
                    guard !SheetInFront.isShowingNow else { return }
                    answer?.give()
                }
                .keyboardShortcut(KeyEquivalent(slot.key), modifiers: [])
                .disabled(answer == nil)
            }
        }
    }

    /// Each key the menu holds, and its item's name while no question takes
    /// it.
    private static let slots: [(key: Character, title: String)] = [
        ("1", "Choice 1"), ("2", "Choice 2"), ("3", "Choice 3"), ("4", "Choice 4"),
        ("t", "True"), ("f", "False"),
    ]
}
