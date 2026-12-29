import XCTest

/// A song playing draws again only what shows where it is: the window's
/// body, the player's and the bottom bar's are built no more while it
/// plays, and the waveform's peaks are drawn no more, counted by the app
/// (`UITestBodyRuns`). A read of the play position in one of them built
/// it again with every move, about thirty times a second, the window's a
/// whole core, and showed nowhere a person or a unit test looks; the
/// peaks drawn again with every move were most of what five lanes cost.
/// Along the way, the waveform's VoiceOver slider moves in whole seconds,
/// read from the song's place rather than the playhead's.
///
/// What it doesn't see: a read in any other view (the loop row, the
/// lyrics, the mixer, the guides), which builds that view alone; a value
/// that moves more slowly than the bound, as a beat at 120 bpm, twice a
/// second; a fader dragged, as nothing is; a body reading the player's
/// own position, which is never built again and so shows it stale; and a
/// display cycle run with nothing built, which only the CPU shows: under
/// UI test the song plays offline, so a zoomed waveform's timeline, which
/// runs only on speakers, never runs.
final class PlaybackRedrawUITests: UITestCase {
    /// How long the song is watched playing.
    private static let secondsWatched: TimeInterval = 4
    /// The most builds of a body, or drawings of the peaks, while it is
    /// watched. A read of the position builds one about thirty times a
    /// second, some 120 in the time watched (114 with the window's read
    /// put back, 2026-12-29), and still 20 on a runner starved to five
    /// frames a second. Playing itself builds none; a run here built the
    /// window and the bar once and the player twice, as the song's details
    /// were saved when its analysis landed a few seconds in (traced with
    /// `Self._logChanges()`, 2026-12-29), so eight leaves that room four
    /// times over on a slower runner.
    private static let mostBuilds = 8
    /// What the app counts, in the order its line says them.
    private static let parts = ["window", "player", "bar", "peaks"]

    @MainActor
    func testPlayingLeavesTheWindowThePlayerTheBarAndThePeaksAlone() throws {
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

        // Assert: none built or drawn again
        let builtSince = try bodyRuns(in: app)
        let more = Self.parts.map {
            (part: $0, times: builtSince[$0, default: 0] - built[$0, default: 0])
        }
        // In the report either way, so a run that passed says how near
        // the bound it came.
        XCTContext.runActivity(
            named: "Built as it played: "
                + more.map { "\($0.part) \($0.times)" }.joined(separator: ", ")
        ) { _ in }
        for (part, times) in more {
            XCTAssertLessThanOrEqual(
                times, Self.mostBuilds, "the \(part) built or drawn \(times) times as it played")
        }
    }

    /// Each part's builds so far, as the line under the columns counts
    /// them: "window 12, player 3, bar 12, peaks 1".
    @MainActor
    private func bodyRuns(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) throws -> [String: Int] {
        let counts = app.staticTexts["Body runs"]
        XCTAssertTrue(counts.appears(within: 5), "the bodies' count shows", file: file, line: line)
        let words = (counts.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? counts.label
        var read: [String: Int] = [:]
        for pair in words.split(separator: ", ") {
            let nameAndCount = pair.split(separator: " ")
            if nameAndCount.count == 2, let count = Int(nameAndCount[1]) {
                read[String(nameAndCount[0])] = count
            }
        }
        return try XCTUnwrap(
            Set(read.keys) == Set(Self.parts) ? read : nil,
            "the bodies' count reads \"\(words)\"", file: file, line: line)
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
