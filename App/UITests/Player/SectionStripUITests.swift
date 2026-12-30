import XCTest

/// The section strip: a part marked inside another, or across where two
/// meet, sits whole on a row beneath it, named and clickable, however the
/// suggestions came. `NestedSectionsTests` pins the rows and which plays;
/// these, that the strip draws and plays them so.
final class SectionStripUITests: UITestCase {
    /// A library of the 64-second Song Long, whose drums, quiet then loud
    /// every 16 seconds, give parts to suggest.
    @MainActor
    private func launch() -> XCUIApplication {
        FixtureLibrary(songs: ["Song Long"]).launch()
    }

    /// A section saved before the suggestions come, inside the first of
    /// them, has a row of its own beneath them once they do: whole and
    /// clickable, never drawn under one (which once made LoopUITests'
    /// `testALoopSavedAsASectionAppearsAboveTheWaveform` flake). Saved
    /// a second in, it most likely comes first, as the beats and then the
    /// sections are found after the song opens; should the suggestions
    /// come first, Bridge must stay clear of them all the same. A click
    /// on the suggestion it lies in, starting with it, names that one.
    @MainActor
    func testASectionSavedBeforeTheSuggestionsStaysClickable() throws {
        // Arrange: the opening second looped and saved as Bridge at once
        let app = launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(LoopUITests.clockMoved(in: app))
        app.typeKey("]", modifierFlags: [])
        LoopUITests.saveLoop(as: "Bridge", in: app)
        let bridge = LoopUITests.band(named: "Bridge", in: app)
        XCTAssertTrue(bridge.appears(within: 5))

        // Act: the suggestions come
        let suggestions = Self.suggestions(besides: "Bridge", in: app)
        XCTAssertTrue(suggestions.firstMatch.appears(within: 30))

        // Assert: Bridge drawn under none
        XCTAssertTrue(
            eventually(within: 5, for: "Bridge clear of every suggestion") {
                suggestions.allElementsBoundByIndex.allSatisfy {
                    !$0.frame.intersects(bridge.frame)
                }
            })

        // Act: paused, the loop cleared, the last suggestion clicked, then
        // Bridge
        app.buttons["Pause"].click()
        app.buttons["Clear Loop"].click()
        let last = try XCTUnwrap(suggestions.allElementsBoundByIndex.last)
        last.click()
        XCTAssertTrue(
            LoopUITests.clock(at: Self.secondsOf(last), in: app).appears(within: 5),
            "at the last one")
        bridge.click()

        // Assert: Bridge's, from its start
        XCTAssertTrue(app.groups["Section"].staticTexts["Bridge"].appears(within: 5))
        XCTAssertTrue(LoopUITests.clock(at: Self.secondsOf(bridge), in: app).exists)

        // Act: the first suggestion clicked, which starts with Bridge
        let first = try XCTUnwrap(
            suggestions.allElementsBoundByIndex.first {
                Self.secondsOf($0) == Self.secondsOf(bridge)
            })
        first.click()

        // Assert: the band clicked is the one named, not Bridge inside it
        let firstTitle = "\(Self.name(of: first))?"
        XCTAssertTrue(app.groups["Section"].staticTexts[firstTitle].appears(within: 5))

        // Act: Next Section
        app.typeKey(.rightArrow, modifierFlags: [.command, .option])

        // Assert: Bridge, the band starting with it, is next
        XCTAssertTrue(app.groups["Section"].staticTexts["Bridge"].appears(within: 5))
        try app.auditAccessibility()
    }

    /// A part marked inside a suggestion, as a chorus's hard bar is, sits
    /// whole on a row beneath it, and a click on either plays it from its
    /// start: the suggestion where it shows, not from the part.
    @MainActor
    func testAPartSavedInsideASuggestionSitsBeneathIt() throws {
        // Arrange: the suggestions in, then a loop a second or more long
        // from a moment in saved as Hard bar
        let app = launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(Self.suggestions(besides: "Hard bar", in: app).firstMatch.appears(within: 30))
        app.buttons["Play"].click()
        XCTAssertTrue(LoopUITests.clockMoved(in: app))
        app.typeKey("[", modifierFlags: [])
        let marked = app.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH 'Loop starts at ' OR value BEGINSWITH 'Loop starts at '")
        ).firstMatch
        XCTAssertTrue(marked.appears(within: 5))
        let markedAt = try XCTUnwrap(LoopUITests.loopTimes(of: marked).first)
        XCTAssertTrue(LoopUITests.clock(at: Int(markedAt) + 2...63, in: app).appears(within: 15))
        app.typeKey("]", modifierFlags: [])

        // Act
        LoopUITests.saveLoop(as: "Hard bar", in: app)

        // Assert: beneath the suggestion it lies in, clear of it
        let hardBar = LoopUITests.band(named: "Hard bar", in: app)
        XCTAssertTrue(hardBar.appears(within: 5))
        // VoiceOver hears which is suggested: "Hard bar, 0:16 to 0:19,
        // inside Verse (suggested)".
        let around = try XCTUnwrap(
            hardBar.label.firstMatch(
                of: #/^Hard bar, \d+:\d\d to \d+:\d\d, inside (.+) \(suggested\)$/#)?
                .output.1, hardBar.label)
        let suggestion = try XCTUnwrap(
            Self.suggestions(besides: "Hard bar", in: app).allElementsBoundByIndex.first {
                $0.label.hasPrefix("\(around) (suggested), ") && $0.frame.minX <= hardBar.frame.minX
                    && hardBar.frame.minX < $0.frame.maxX
            })
        XCTAssertTrue(
            eventually(within: 5, for: "Hard bar a row beneath \(around)") {
                hardBar.frame.minY >= suggestion.frame.maxY
            })

        // Act: paused, the loop cleared, Hard bar clicked
        app.buttons["Pause"].click()
        app.buttons["Clear Loop"].click()
        hardBar.click()

        // Assert: named, and VoiceOver hears it's the band playing
        XCTAssertTrue(app.groups["Section"].staticTexts["Hard bar"].appears(within: 5))
        XCTAssertTrue(LoopUITests.clock(at: Self.secondsOf(hardBar), in: app).appears(within: 5))
        XCTAssertTrue(eventually(within: 5, for: "Hard bar selected") { hardBar.isSelected })

        // Act: the suggestion clicked where it shows
        suggestion.click()

        // Assert: it plays, from its own start
        XCTAssertTrue(app.groups["Section"].staticTexts["\(around)?"].appears(within: 5))
        XCTAssertTrue(LoopUITests.clock(at: Self.secondsOf(suggestion), in: app).appears(within: 5))
        try app.auditAccessibility()
    }

    /// A part saved across where two suggestions meet, as a way into a
    /// chorus is, is said to lie across both: VoiceOver hears "Way in,
    /// 0:14 to 0:18, across Verse (suggested) and Chorus (suggested)".
    @MainActor
    func testAPartSavedAcrossTwoSuggestionsIsSaidToLieAcrossThem() throws {
        // Arrange: the suggestions in, and one that starts where another
        // ends clicked
        let app = launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        let suggestions = Self.suggestions(besides: "Way in", in: app)
        XCTAssertTrue(suggestions.firstMatch.appears(within: 30))
        let bands = suggestions.allElementsBoundByIndex
        let (before, after) = try XCTUnwrap(
            bands.lazy.compactMap { band -> (XCUIElement, XCUIElement)? in
                let end = LoopUITests.loopTimes(of: band).last
                return bands.first { LoopUITests.loopTimes(of: $0).first == end }.map { (band, $0) }
            }.first, "two suggestions that meet")
        let meet = try XCTUnwrap(LoopUITests.loopTimes(of: after).first)
        after.click()
        XCTAssertTrue(LoopUITests.clock(at: Self.secondsOf(after), in: app).appears(within: 5))

        // A loop from there, two seconds or more long, its start then
        // moved eight beats earlier, into the suggestion before
        app.typeKey("[", modifierFlags: [])
        app.buttons["Play"].click()
        XCTAssertTrue(LoopUITests.clock(at: Int(meet) + 2...63, in: app).appears(within: 15))
        app.typeKey("]", modifierFlags: [])
        app.typeKey(" ", modifierFlags: [])
        for _ in 0..<8 { app.typeKey(.leftArrow, modifierFlags: .option) }
        let loop = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Loop ' OR value BEGINSWITH 'Loop '")
        ).firstMatch
        XCTAssertTrue(
            eventually(within: 5, for: "the loop starting before \(meet) s") {
                (LoopUITests.loopTimes(of: loop).first ?? meet) < meet - 0.5
            })

        // Act
        LoopUITests.saveLoop(as: "Way in", in: app)

        // Assert: across both, each said to be suggested
        let wayIn = LoopUITests.band(named: "Way in", in: app)
        XCTAssertTrue(wayIn.appears(within: 5))
        let across =
            ", across \(Self.name(of: before)) (suggested) and \(Self.name(of: after)) (suggested)"
        XCTAssertTrue(wayIn.label.hasSuffix(across), wayIn.label)
        try app.auditAccessibility()
    }
}

extension SectionStripUITests {
    /// The bands of the sections the app suggests ("Verse (suggested),
    /// 0:16 to 0:32"), but the one named `saved`.
    @MainActor
    private static func suggestions(
        besides saved: String, in app: XCUIApplication
    )
        -> XCUIElementQuery
    {
        app.buttons.matching(
            NSPredicate(
                format: "label CONTAINS ' (suggested), ' AND NOT label BEGINSWITH %@", "\(saved), ")
        )
    }

    /// A suggestion's name, as its band reads it first: "Verse" of
    /// "Verse (suggested), 0:16 to 0:32".
    @MainActor
    private static func name(of band: XCUIElement) -> String {
        band.label.components(separatedBy: " (suggested), ").first ?? band.label
    }

    /// The second a section's band says it starts at ("Verse (suggested),
    /// 0:16 to 0:32"), as the play clock shows it.
    @MainActor
    private static func secondsOf(_ band: XCUIElement) -> ClosedRange<Int> {
        let start = Int(LoopUITests.loopTimes(of: band).first ?? -1)
        return start...start
    }
}
