import Library

extension LibrarySwitchQuestion {
    /// Asks it in an alert, its first choice Return's, and Escape staying.
    @MainActor
    func ask() -> Answer {
        let chosen = AlertQuestion.ask(
            title: title, text: text,
            buttons: choices.map { .init(title: $0.title, isDestructive: $0.isDestructive) },
            escape: escapeChoice.flatMap(choices.firstIndex(of:)))
        return chosen.map { choices[$0].answer } ?? .stay
    }
}
