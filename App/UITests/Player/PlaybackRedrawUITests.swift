import XCTest

/// A song playing draws again only what shows where it is: the window's
/// body and the player's are built no more while it plays, counted by the
/// app (`UITestBodyRuns`). A read of the play position in either built
/// the whole window again with every move, about thirty times a second,
/// which took a whole core and showed nowhere a person or a unit test
/// looks. Along the way, the waveform's VoiceOver slider moves in whole
/// seconds, read from the song's place rather than the playhead's frames.
final class PlaybackRedrawUITests: UITestCase {
    /// How long the song is watched playing.
    private static let secondsWatched: TimeInterval = 4
    /// The most builds of either body while it is watched. A read of the
    /// position builds one about thirty times a second, some 120 in the
    /// time watched (114 with the window's read put back, 2026-12-29),
    /// and still 20 on a runner starved to five frames a second. Playing
    /// itself builds neither; a run here built the window once and the
    /// player twice, for what else the song's first seconds bring, so
    /// eight leaves that room four times over on a slower runner.
    private static let mostBuilds = 8

    @MainActor
    func testPlayingBuildsNeitherTheWindowNorThePlayerAgain() throws {
        // Arrange: the long song playing past its first second
        var library = FixtureLibrary(songs: ["Song Long"])
        library.countsBodyRuns = true
        let app = library.launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 30), "the song opens")
        let position = app.sliders["Song position"]
        app.buttons["Play"].click()
        XCTAssertTrue(app.buttons["Pause"].appears(within: 5), "the song plays")
        XCTAssertTrue(
            position.satisfies(within: 10) { ($0.value as? Double ?? 0) >= 1 },
            "past its first second")
        let built = try bodyRuns(in: app)
        let start = try seconds(of: position)

        // Act: the song plays on, watched; slept, as the test is of time
        // passing with nothing done
        Thread.sleep(forTimeInterval: Self.secondsWatched)

        // Assert: it played on, and VoiceOver hears whole seconds
        let end = try seconds(of: position)
        XCTAssertGreaterThanOrEqual(end - start, 2, "the song played on, from \(start) to \(end)")
        XCTAssertEqual(end, end.rounded(.down), "the position slider reads whole seconds")
        XCTAssertEqual(position.label, "Song position", "the position slider keeps its name")

        // Assert: neither body built again
        let builtSince = try bodyRuns(in: app)
        // In the report either way, so a run that passed says how near
        // the bound it came.
        XCTContext.runActivity(
            named: "Built as it played: the window \(builtSince.window - built.window), "
                + "the player \(builtSince.player - built.player)"
        ) { _ in }
        XCTAssertLessThanOrEqual(
            builtSince.window - built.window, Self.mostBuilds,
            "the window's body was built \(builtSince.window - built.window) times as it played")
        XCTAssertLessThanOrEqual(
            builtSince.player - built.player, Self.mostBuilds,
            "the player's body was built \(builtSince.player - built.player) times as it played")
    }

    /// The window's and the player's bodies built so far, as the line
    /// under the columns counts them: "window 12, player 3".
    @MainActor
    private func bodyRuns(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) throws -> (window: Int, player: Int) {
        let counts = app.staticTexts["Body runs"]
        XCTAssertTrue(counts.appears(within: 5), "the bodies' count shows", file: file, line: line)
        let words = (counts.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? counts.label
        let numbers = words.split { !$0.isNumber }.compactMap { Int($0) }
        let both = try XCTUnwrap(
            numbers.count == 2 ? numbers : nil, "the bodies' count reads \"\(words)\"",
            file: file, line: line)
        return (both[0], both[1])
    }

    /// Where the position slider stands, in seconds.
    @MainActor
    private func seconds(
        of position: XCUIElement, file: StaticString = #filePath, line: UInt = #line
    ) throws -> Double {
        try XCTUnwrap(
            position.value as? Double, "the position slider reads a number", file: file, line: line)
    }
}
