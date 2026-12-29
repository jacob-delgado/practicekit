import Practice
import Testing

/// The keys that press the flash card's buttons, as their hints and help
/// tags name them.
struct CardKeyTests {
    @Test(arguments: [
        (CardKey.returnKey, "↩", "Return", "I Knew It (Return)"),
        (.delete, "⌫", "Delete", "I Knew It (Delete)"),
        (.letterP, "P", "P", "I Knew It (P)"),
    ])
    func aKeyIsShownAsTheKeyboardMarksItAndNamedInItsButtonsHelp(
        key: CardKey, symbol: String, name: String, help: String
    ) {
        // Act
        let said = (key.symbol, key.name, key.help(naming: "I Knew It"))

        // Assert
        #expect(said == (symbol, name, help))
    }
}
