import XCTest

/// Launches the app with one song and opens Theory and Cards, where each
/// of the page's suites starts.
@MainActor
func openLearn() -> XCUIApplication {
    let app = FixtureLibrary(songs: ["Song A"]).launch()
    XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
    app.outlines["Songs"].staticTexts["Theory and Cards"].click()
    XCTAssertTrue(app.staticTexts["Theory and Cards"].appears(within: 5))
    return app
}

extension XCUIApplication {
    /// Opens the flash card's deck `name`, first scrolling the page until
    /// its choice is in sight: at the window's first size the next lesson's
    /// line and the Due card can push the decks below its bottom edge,
    /// where a click fails ("Not hittable: RadioButton 'Fretboard'").
    @MainActor
    func chooseDeck(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let deck = radioButtons[name]
        XCTAssertTrue(deck.appears(within: 5), "the \(name) deck", file: file, line: line)
        let page = scrollViews.containing(.radioButton, identifier: name).firstMatch
        for _ in 0..<4 where !page.frame.contains(deck.frame) {
            page.scroll(byDeltaX: 0, deltaY: page.frame.midY - deck.frame.midY)
        }
        XCTAssertTrue(
            page.frame.contains(deck.frame) && deck.isHittable, "the \(name) deck in sight",
            file: file, line: line)
        deck.click()
    }
}

extension XCUIApplication {
    /// Whether `element`'s help tag comes up within `timeout`, the pointer
    /// resting on it, saying `words` where XCUI reads them. On macOS 27.3
    /// a help tag has no label or value, so its words are unit tested
    /// where the package builds them (`ModeGuide.rungHelp`, `CardKey`),
    /// and a tag is told from another left showing by where it comes up:
    /// across the pointer, which `hover()` rests on the element's middle,
    /// just under it, or just over it where the screen's bottom edge has
    /// no room, as on CI's 1024-point display, where AppKit also moves a
    /// tag left from a right edge.
    @MainActor
    func showsHelpTag(
        of element: XCUIElement, saying words: String, within timeout: TimeInterval
    ) -> Bool {
        let pointer = CGPoint(x: element.frame.midX, y: element.frame.midY)
        return eventually(within: timeout, for: "\(element)'s help tag") {
            helpTags.allElementsBoundByIndex.contains { tag in
                let frame = tag.frame
                let across = (frame.minX - 4...frame.maxX + 4).contains(pointer.x)
                let near =
                    (0...40).contains(frame.minY - pointer.y)
                    || (0...40).contains(pointer.y - frame.maxY)
                return across && near && tag.says(words)
            }
        }
    }
}

extension XCUIElement {
    /// Whether the element's label or value is `words`, or it has neither,
    /// as a help tag on macOS 27.3 doesn't.
    @MainActor
    fileprivate func says(_ words: String) -> Bool {
        let value = value as? String ?? ""
        guard !label.isEmpty || !value.isEmpty else { return true }
        return label == words || value == words
    }
}

extension XCUIApplication {
    /// The key under the neck: a container named for what it is a key
    /// to, with a text for each mark the board shows.
    @MainActor var neckKey: XCUIElement {
        let name = "Key to the neck's marks"
        return descendants(matching: .any).matching(
            NSPredicate(format: "label == %@ OR value == %@", name, name)
        ).element(boundBy: 0)
    }
}

extension XCUIElement {
    /// The words of every text in this element, joined by "; ", each its
    /// label, or its value where the label is empty.
    @MainActor var textsWords: String {
        staticTexts.allElementsBoundByIndex
            .map { $0.label.isEmpty ? ($0.value as? String ?? "") : $0.label }
            .joined(separator: "; ")
    }
}
