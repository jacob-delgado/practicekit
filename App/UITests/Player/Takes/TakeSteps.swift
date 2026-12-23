import XCTest

/// A take in a UI test, recorded the way a person does.
extension XCUIApplication {
    /// Records a take of the four-second song open (Song A, Song 120)
    /// to its end, which keeps it: R starts it, and the song's end, not
    /// a second R, stops it. On CI the two seconds slept before a second
    /// R, with XCTest's waits for the app around them, overran the song:
    /// its end kept the take, and the late R began a second from the
    /// top, which a report then offered beside the first.
    @MainActor
    func recordTheSongToItsEnd(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            buttons["Record"].appears(within: 10), "the song opens", file: file, line: line)
        typeKey("r", modifierFlags: [])
        let take = checkBoxes.matching(NSPredicate(format: "label BEGINSWITH 'Take 1, from '"))
            .firstMatch
        XCTAssertTrue(
            take.appears(within: 15), "the take kept at the song's end", file: file, line: line)
    }
}
