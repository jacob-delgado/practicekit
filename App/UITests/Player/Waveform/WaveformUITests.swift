import XCTest

/// The waveform under the pointer: hovering shows a line and the time
/// there, a click while paused moves the place and the playhead there,
/// and a drag across a passage loops it. What is drawn, which
/// accessibility doesn't see, is read from the waveform's picture
/// (`WaveformPicture`). The playhead moving smoothly as a song plays, a
/// zoomed song scrolling, and the band drawn as a drag goes are checked
/// by hand: under UI test the song plays offline, and a drag can't be
/// pictured halfway.
final class WaveformUITests: UITestCase {
    /// The 64-second Song Long open, paused at its start, and its
    /// waveform: the whole song across the player.
    @MainActor
    private func openLongSong() -> (app: XCUIApplication, waveform: XCUIElement) {
        let app = FixtureLibrary(songs: ["Song Long"]).launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 30), "the song opens")
        let waveform = app.sliders["Song position"]
        XCTAssertTrue(waveform.appears(within: 5), "its waveform shows")
        return (app, waveform)
    }

    /// Where the waveform's slider stands, in whole seconds.
    @MainActor
    private static func seconds(of waveform: XCUIElement) -> Double {
        waveform.value as? Double ?? -1
    }

    /// The waveform `fraction` of the way across, halfway down.
    @MainActor
    private static func point(_ fraction: Double, on waveform: XCUIElement) -> XCUICoordinate {
        waveform.coordinate(withNormalizedOffset: CGVector(dx: fraction, dy: 0.5))
    }

    @MainActor
    func testHoveringShowsALineAndTheTimeUnderThePointer() throws {
        // Arrange: the pointer off the waveform
        let (app, waveform) = openLongSong()
        app.buttons["Play"].hover()
        let before = try XCTUnwrap(WaveformPicture(of: waveform), "pictured with no pointer")

        // Act: the pointer halfway along
        Self.point(0.5, on: waveform).hover()

        // Assert: the time there, 0:32 of 1:04, and a line under it
        XCTAssertTrue(
            eventually(within: 5, for: "the time under the pointer, 0:32") {
                WaveformPicture(of: waveform)?.times().contains { (31...33).contains($0) } == true
            })
        let hovered = try XCTUnwrap(WaveformPicture(of: waveform), "pictured under the pointer")
        XCTAssertTrue(hovered.differs(at: 0.5, from: before), "a line under the pointer")

        // Act: the pointer off the waveform again
        app.buttons["Play"].hover()

        // Assert: neither left behind
        XCTAssertTrue(
            eventually(within: 5, for: "the line gone") {
                WaveformPicture(of: waveform).map { !$0.differs(at: 0.5, from: before) } == true
            })
        let left = try XCTUnwrap(WaveformPicture(of: waveform), "pictured as the pointer left")
        XCTAssertEqual(left.times(), [], "no time left written")
    }

    @MainActor
    func testAClickWhilePausedMovesThePlaceAndThePlayheadThere() throws {
        // Arrange
        let (app, waveform) = openLongSong()
        app.buttons["Play"].hover()
        let before = try XCTUnwrap(WaveformPicture(of: waveform), "pictured at the start")

        // Act: a click three quarters along, the pointer then moved off,
        // so its line isn't taken for the playhead
        Self.point(0.75, on: waveform).click()
        app.buttons["Play"].hover()

        // Assert: the place there, 0:48 of 1:04, the playhead drawn there,
        // and the song still paused
        XCTAssertTrue(
            waveform.satisfies(within: 5) { (47...48).contains(Self.seconds(of: $0)) },
            "the place at 0:48, not \(Self.seconds(of: waveform))")
        XCTAssertTrue(
            eventually(within: 5, for: "the playhead at 0:48") {
                WaveformPicture(of: waveform)?.differs(at: 0.75, from: before) == true
            })
        XCTAssertTrue(app.buttons["Play"].exists, "still paused")
    }

    @MainActor
    func testDraggingAcrossAPassageLoopsIt() throws {
        // Arrange
        let (app, waveform) = openLongSong()
        app.buttons["Play"].hover()
        let before = try XCTUnwrap(WaveformPicture(of: waveform), "pictured with no loop")

        // Act: a drag from a quarter of the way along to halfway
        Self.point(0.25, on: waveform).click(
            forDuration: 0.1, thenDragTo: Self.point(0.5, on: waveform))
        app.buttons["Play"].hover()

        // Assert: looped from 0:16 to 0:32, said under the waveform, its
        // band drawn there, and the place at its start
        let loop = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Loop ' OR value BEGINSWITH 'Loop '")
        ).firstMatch
        XCTAssertTrue(loop.appears(within: 5), "the loop said")
        let words = (loop.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? loop.label
        let edges = words.matches(of: /(\d+):(\d\d(?:\.\d)?)/).compactMap { match in
            Double(match.output.2).map { Double(Int(match.output.1) ?? 0) * 60 + $0 }
        }
        XCTAssertEqual(edges.count, 2, "the loop's start and end in \"\(words)\"")
        XCTAssertEqual(edges.first ?? 0, 16, accuracy: 0.6, "starts at 0:16: \"\(words)\"")
        XCTAssertEqual(edges.last ?? 0, 32, accuracy: 0.6, "ends at 0:32: \"\(words)\"")
        XCTAssertTrue(
            eventually(within: 5, for: "the loop's band drawn") {
                WaveformPicture(of: waveform)?.differs(at: 0.375, from: before) == true
            })
        XCTAssertTrue(
            waveform.satisfies(within: 5) { (15...16).contains(Self.seconds(of: $0)) },
            "the place at the loop's start, not \(Self.seconds(of: waveform))")
    }
}
