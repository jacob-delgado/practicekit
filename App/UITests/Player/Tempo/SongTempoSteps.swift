import XCTest

/// Steps the Song Tempo suites share: opening the song whose tempo was
/// found, and tapping along by key.
extension XCUIApplication {
    /// Opens Song 120, whose tempo was found on import, in the player of
    /// `window` (the app's front window by default), and gives the button
    /// that checks its tempo in Song Tempo.
    @MainActor
    @discardableResult
    func openSong120(in window: XCUIElement? = nil) -> XCUIElement {
        openSong(estimatedAt: 120, in: window)
    }

    /// Opens the song named for the tempo estimated on its import ("Song
    /// 116"), whose drums all pulse at 120, so its beats are found at 120
    /// whatever was estimated; gives the button that checks its tempo.
    @MainActor
    @discardableResult
    func openSong(estimatedAt bpm: Int, in window: XCUIElement? = nil) -> XCUIElement {
        let window = window ?? windows.firstMatch
        window.outlines["Songs"].staticTexts["Song \(bpm)"].click()
        XCTAssertTrue(
            window.songTempo(reading: "\(bpm) BPM, estimated").appears(within: 10))
        window.waitForTheSongsKey()
        return window.buttons["Check Tempo…"]
    }

    /// Presses T ten times, `seconds` apart on a clock rather than after
    /// each key: a key's delivery stalls now and then, and the taps after
    /// a stall catch up, so enough gaps still agree.
    @MainActor
    func tapTempo(every seconds: TimeInterval) {
        let start = Date.now
        for beat in 0..<10 {
            Thread.sleep(until: start + Double(beat) * seconds)
            typeKey("t", modifierFlags: [])
        }
    }
}

/// Reading a song's tempo, and choosing and typing one in Song Tempo.
extension XCUIElement {
    /// The song's tempo in this element, once it reads `line`: "120 BPM".
    @MainActor
    func songTempo(reading line: String) -> XCUIElement {
        staticTexts.matching(
            NSPredicate(format: "label == 'Song Tempo' AND value == %@", line)
        ).firstMatch
    }

    /// Chooses the tempo `line` reads in this sheet ("60 BPM, half: if
    /// your foot lands…") by its circle, where a person clicks: a grouped
    /// form's radio row is as wide as the box, and its middle, between the
    /// words and the circle, chooses nothing. The circle sits beside the
    /// first line of words, which may wrap onto a second.
    @MainActor
    func chooseTempo(_ line: String) {
        tempoRow(line).coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0))
            .withOffset(CGVector(dx: -8, dy: 8)).click()
    }

    /// The tempo `line` reads in this sheet. On a screen too short for the
    /// sheet (CI's is 1024 by 768) its tempos scroll, and the form draws
    /// only the rows in view, so a row not drawn is scrolled to, at the
    /// form's end, where the rows below the first screen are.
    @MainActor
    func tempoRow(_ line: String) -> XCUIElement {
        let row = radioButtons["Tempo, \(line)"]
        if !row.exists { scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: -3_000) }
        return row
    }

    /// Opens this sheet's tempo field, as a tab prints a tempo, and gives
    /// it, everything in it selected to type over.
    @MainActor
    func openTempoField() -> XCUIElement {
        buttons["Tempo chosen"].click()
        let field = textFields["Tempo chosen in beats a minute"]
        XCTAssertTrue(field.appears(within: 5))
        field.typeKey("a", modifierFlags: .command)
        return field
    }
}

/// What Song Tempo lists for Song 120, found at 120 BPM.
enum Song120Tempo {
    static let found = "120 BPM, estimated"
    static let half =
        "60 BPM, half: if your foot lands on every other beat at 120, as in a ballad with busy "
        + "hi-hats"
}
