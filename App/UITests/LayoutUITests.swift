import XCTest

/// Every screen fits the window, down to the smallest window a 13-inch
/// laptop shows: nothing is laid out under the player bar, nothing spills
/// past the window's edge, and no text is squeezed into a sliver. These are
/// the ways the screens broke before, while every other test still passed.
final class LayoutUITests: UITestCase {
    /// The sidebar's screens, by their row's name.
    private static let screens = [
        "Play", "Today", "Progress", "Journal", "Import", "Theory and Cards", "Song A",
    ]

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    /// A window opens at its first size, whatever the launch before left:
    /// AppKit keeps a window's frame in the app's settings and opens the
    /// next window at it, so each launch but a relaunch forgets it
    /// (`UITestLayouts`). Without that, a test laid out for a small screen
    /// checked a window a wider test had left.
    @MainActor
    func testAWindowOpensAtItsFirstSizeWhateverTheLaunchBeforeLeft() {
        // Arrange: a launch laid out for a big screen leaves a wide window
        let wide = FixtureLibrary(songs: ["Song A"], screen: "1600x1000").launch()
        XCTAssertTrue(wide.outlines["Songs"].appears(within: 10), "the first launch's window opens")
        XCTAssertGreaterThan(
            wide.windows.firstMatch.frame.width, 900, "the first launch's window is wide")
        wide.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(
            eventually(within: 10, for: "the app to quit") { wide.state == .notRunning },
            "the first launch quits")

        // Act
        let small = FixtureLibrary(songs: ["Song A"], screen: "800x600").launch()

        // Assert
        XCTAssertTrue(small.outlines["Songs"].appears(within: 10), "the next launch's window opens")
        XCTAssertLessThanOrEqual(
            small.windows.firstMatch.frame.width, 800,
            "the window opens at its first size for the small screen, not the last launch's")
    }

    /// Along the way, the bar's line with no song open reads in whole
    /// words, never cut mid-sentence.
    @MainActor
    func testEveryScreenFitsTheUsualWindow() throws {
        // Act: launched, no song open
        let app = FixtureLibrary(songs: ["Song A"]).launch()

        // Assert: the bar says what to do in the words that fit, not
        // "Choose a song in the sidebar to…"
        let idle = app.groups["PlayerBar"].descendants(matching: .any).matching(
            NSPredicate(
                format: "label CONTAINS %@ OR value CONTAINS %@", "Choose a song in the sidebar.",
                "Choose a song in the sidebar.")
        ).firstMatch
        XCTAssertTrue(idle.appears(within: 10), "the bar's line with no song, whole")

        // Act & Assert: every screen
        try checkEveryScreen(in: app)
    }

    /// Along the way, with Song A open last, the bar's position, shown
    /// alone where the position and length don't both fit, still says the
    /// length to VoiceOver.
    @MainActor
    func testEveryScreenFitsTheSmallestWindow() throws {
        // Arrange: 90% of 800 by 600 is under the window's minimum, so the
        // window opens at that minimum
        let app = FixtureLibrary(songs: ["Song A"], screen: "800x600").launch()

        // Act & Assert
        try checkEveryScreen(in: app)

        // Assert: the position with the length, Song A open
        let position = app.groups["PlayerBar"].descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "0:00 of ", "0:00 of ")
        ).firstMatch
        XCTAssertTrue(position.appears(within: 5), "the bar's position says the song's length")
    }

    /// Then, with the bar at its fullest, a session with a song on its
    /// last step, the bar fits the window, the rig a button, as in every
    /// session, which opens its controls in a popover that Escape closes.
    @MainActor
    func testEveryScreenFitsTheSmallestWindowWithTheRigOn() throws {
        // Arrange: the rig on
        let app = FixtureLibrary(songs: ["Song A"], screen: "800x600").launch()
        let play = app.outlines["Songs"].staticTexts["Play"]
        XCTAssertTrue(play.appears(within: 10))
        // The window settles at its minimum size before the click lands.
        XCTAssertTrue(play.satisfies(within: 5) { $0.isHittable })
        play.click()
        app.buttons["Turn Amp On"].click()
        let bar = app.groups["PlayerBar"]
        let rig = bar.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Rig '")).firstMatch
        XCTAssertTrue(rig.appears(within: 5), "the rig in the bar")

        // Act & Assert: every screen
        try checkEveryScreen(in: app)

        // Act: a session with Song A, on its last step
        app.outlines["Songs"].staticTexts["Today"].click()
        app.startSession(song: "Song A")
        let finish = bar.buttons.matching(
            NSPredicate(format: "label IN %@", ["Finish and Save", "Finish"])
        ).firstMatch
        for _ in 0..<20 where !finish.exists {
            app.typeKey(.rightArrow, modifierFlags: .command)
        }
        XCTAssertTrue(finish.appears(within: 5), "the session's last step")

        // Assert: the bar within the window, the rig a button
        checkBar(bar, in: app.windows.firstMatch.frame)
        XCTAssertFalse(bar.buttons["Turn Amp Off"].exists, "the rig's controls not in the bar")

        // Act: open it
        rig.click()

        // Assert: its controls, in a popover named for it
        let popover = app.popovers.firstMatch
        XCTAssertTrue(
            popover.buttons["Turn Amp Off"].appears(within: 5), "the rig's controls open")
        try app.auditAccessibility()

        // Act: Escape
        app.typeKey(.escape, modifierFlags: [])

        // Assert: closed, the rig still on
        XCTAssertTrue(popover.buttons["Turn Amp Off"].disappears(within: 5), "Escape closes it")
        XCTAssertTrue(rig.exists, "the rig still on")
    }

    /// In the smallest window, on every step of a session with a song
    /// open, the song's volume is a speaker button, which opens the
    /// slider in a popover, as a narrow Mac window collapses a slider:
    /// stepping never turns it back into a slider. The popover's arrow
    /// keys move it 5% a press as it opens, onto whole 5%s, and Escape
    /// closes it, the button saying the level. Playback › Song Quieter and
    /// Song Louder (⌘↓, ⌘↑) do the same from anywhere; at silence the
    /// speaker shows its slash, and nothing beside it moves.
    @MainActor
    func testTheSongsVolumeIsAButtonOnEveryStepInTheSmallestWindow() throws {
        // Arrange: the smallest window, a session with Song A
        let app = FixtureLibrary(songs: ["Song A"], screen: "800x600").launch()
        app.startSession(song: "Song A")
        let bar = app.groups["PlayerBar"]
        let volume = bar.buttons["Song Volume"]
        let finish = bar.buttons.matching(
            NSPredicate(format: "label IN %@", ["Finish and Save", "Finish"])
        ).firstMatch

        // Act & Assert: every step, to the last
        for step in 1...20 {
            XCTAssertTrue(volume.appears(within: 5), "the song's volume a button on step \(step)")
            XCTAssertFalse(
                bar.sliders["Song volume"].exists, "no slider in the bar on step \(step)")
            if finish.exists { break }
            app.typeKey(.rightArrow, modifierFlags: .command)
        }
        XCTAssertTrue(finish.exists, "the session's last step")

        // Act: open it
        volume.click()

        // Assert: the slider, in a popover
        let slider = app.popovers.sliders["Song volume"]
        XCTAssertTrue(slider.appears(within: 5), "the button opens the slider")
        try app.auditAccessibility()

        // Act: a key
        app.typeKey(.leftArrow, modifierFlags: [])

        // Assert: down 5%
        XCTAssertTrue(
            volume.satisfies(within: 5) { $0.value as? String == "95%" },
            "the left arrow turns the song down 5%")

        // Act: the slider dragged between stops, then a key
        slider.adjust(toNormalizedSliderPosition: 0.83)
        XCTAssertTrue(
            volume.satisfies(within: 5) { $0.value as? String != "95%" }, "the slider dragged")
        app.typeKey(.leftArrow, modifierFlags: [])

        // Assert: on the stop below, not 5% under where it was
        XCTAssertTrue(
            volume.satisfies(within: 5) { $0.value as? String == "80%" },
            "a press from between 80% and 85% lands on 80%")

        // Act: Escape
        app.typeKey(.escape, modifierFlags: [])

        // Assert: closed
        XCTAssertTrue(slider.disappears(within: 5), "Escape closes it")

        // Act: Playback › Song Louder
        app.menuBars.menuBarItems["Playback"].click()
        app.menuBars.menuItems["Song Louder"].click()

        // Assert: up 5%
        XCTAssertTrue(
            volume.satisfies(within: 5) { $0.value as? String == "85%" },
            "Song Louder turns the song up 5%")

        // Act: Song Quieter's key down to silence
        let click = bar.buttons.matching(
            NSPredicate(format: "label IN %@", ["Start the Click", "Stop the Click"])
        ).firstMatch
        let clickAt = click.frame.minX
        for _ in 0..<17 { app.typeKey(.downArrow, modifierFlags: .command) }

        // Assert: silent, nothing beside the speaker moved
        XCTAssertTrue(
            volume.satisfies(within: 5) { $0.value as? String == "0%" },
            "⌘↓ turns the song down to silence")
        XCTAssertEqual(
            click.frame.minX, clickAt, accuracy: 0.5,
            "the speaker as wide silent as with its waves, the click beside it where it was")
    }

    /// In the window a 1024-point screen opens, as CI's, with the rig on,
    /// stepping through a session with a song never changes the bar's
    /// forms, from the moment a step shows through its first second: on
    /// every step, the last too, the song's volume keeps its form, the
    /// click and the rig's button keep their places, the rig at the bar's
    /// end, the guitar's level stays away, and Stop, Previous and the
    /// button onward, Next Step or Finish and Save, keep their edges
    /// (docs/design.md, *Bottom of every screen*). Along the way:
    /// - on Tune, which doesn't open the song, the song's volume is there,
    ///   dimmed, saying the level the song plays at, and Playback's Song
    ///   Louder and Song Quieter are dimmed;
    /// - the volume opened on Hear it first closes as ⌘→ moves to the
    ///   scale, which doesn't open the song, never left open empty;
    /// - the scale keeps its own tempo between − and +, which outlasts
    ///   the guitar's level;
    /// - a double-click on Next Step on the step before the last lands on
    ///   the last step without finishing the session.
    @MainActor
    func testWithTheRigOnStepsNeverChangeTheBarsForms() throws {
        // Arrange: the rig on, a session with Song A and a scale
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let play = app.outlines["Songs"].staticTexts["Play"]
        XCTAssertTrue(play.appears(within: 10), "the sidebar")
        play.click()
        app.buttons["Turn Amp On"].click()
        app.outlines["Songs"].staticTexts["Today"].click()
        app.startSession("15 min", song: "Song A", drills: ["Scale"])
        let bar = app.groups["PlayerBar"]
        let rig = bar.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Rig '")).firstMatch
        XCTAssertTrue(rig.appears(within: 5), "the rig in the bar")
        XCTAssertTrue(
            bar.progressIndicators["Guitar input level"].disappears(within: 5),
            "in CI's window, no guitar's level beside the rig: it goes before a step's tempo")
        let steps = try XCTUnwrap(Self.stepCount(in: bar), "the session's steps counted")
        let first = BarForms(of: bar)

        // Act & Assert: Tune, its song's volume dimmed with Playback's
        checkForms(of: bar, against: first, on: 1)
        let volume = bar.buttons["Song Volume"]
        XCTAssertTrue(volume.appears(within: 5), "the song's volume on Tune")
        XCTAssertFalse(volume.isEnabled, "the song's volume dimmed on Tune")
        XCTAssertEqual(volume.value as? String, "100%", "it says the level the song plays at")
        XCTAssertEqual(
            app.enabledItems(in: "Playback", of: ["Song Louder", "Song Quieter"]), [],
            "Song Louder and Song Quieter dimmed with it")

        // Act: Hear it first, its volume opened
        step(to: 2, in: app, bar: bar)
        checkForms(of: bar, against: first, on: 2)
        volume.click()
        XCTAssertTrue(
            app.popovers.sliders["Song volume"].appears(within: 5),
            "the volume opens on Hear it first")

        // Act: ⌘→ to the scale, which doesn't open the song
        step(to: 3, in: app, bar: bar)

        // Assert: the volume closed with the song
        XCTAssertTrue(
            app.popovers.firstMatch.disappears(within: 5),
            "the volume's popover closes as the step closes the song")
        XCTAssertTrue(
            bar.buttons["Click Slower"].appears(within: 5) && bar.buttons["Click Faster"].exists,
            "the scale's own tempo between − and +, kept after the guitar's level goes")

        // Act & Assert: every step to the one before the last
        checkForms(of: bar, against: first, on: 3)
        for step in 4..<steps {
            self.step(to: step, in: app, bar: bar)
            checkForms(of: bar, against: first, on: step)
        }

        // Act: a double-click on Next Step
        bar.buttons["Next Step"].doubleClick()

        // Assert: on the last step, not finished
        XCTAssertTrue(
            Self.title(of: steps, in: bar).appears(within: 5), "the double-click moved on a step")
        XCTAssertTrue(
            app.sheets.buttons["Done"].staysAway(for: 2),
            "the double-click's second click didn't finish the session")
        XCTAssertTrue(bar.buttons["Finish and Save"].exists, "Finish and Save on the last step")
        checkForms(of: bar, against: first, on: steps)
    }

    /// In the window as designed, 1200 points as a wide screen opens it,
    /// a session's song volume is its slider, the rig off and on (from
    /// 1051 points wide, and 1157 with the rig, docs/design.md, *Bottom
    /// of every screen*), on the scale step, the bar's widest, and on the
    /// Play screen, where the song isn't open, dimmed. It runs only on a
    /// display that opens a window that wide: CI's caps it at 1024.
    @MainActor
    func testInTheWindowAsDesignedASessionsVolumeIsItsSlider() throws {
        // Arrange: a session with Song A and a scale, on its scale step
        let app = FixtureLibrary(songs: ["Song A"], screen: "1600x1000").launch()
        try XCTSkipIf(
            app.windows.firstMatch.frame.width < 1157,
            "The display is too narrow for the volume's slider beside the rig, as CI's is")
        app.startSession("15 min", song: "Song A", drills: ["Scale"])
        let bar = app.groups["PlayerBar"]
        step(to: 2, in: app, bar: bar)

        // Act
        step(to: 3, in: app, bar: bar)

        // Assert: the slider, the rig off
        let slider = bar.sliders["Song volume"]
        XCTAssertTrue(slider.appears(within: 5), "the volume a slider on the scale step")

        // Act: the rig on, from Play
        app.goToPlay()
        app.buttons["Turn Amp On"].click()

        // Assert: still the slider, beside the rig
        let rig = bar.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Rig '")).firstMatch
        XCTAssertTrue(rig.appears(within: 5), "the rig in the bar")
        XCTAssertTrue(
            slider.keeps(for: 1) { $0.exists && !$0.isEnabled },
            "the volume still a slider with the rig on, dimmed where the song isn't open")
    }
}

/// What every screen and the bar are checked for.
extension LayoutUITests {
    @MainActor
    fileprivate func checkEveryScreen(in app: XCUIApplication) throws {
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.appears(within: 10))
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(bar.exists, "the player bar is on every screen")
        let settings = app.buttons["Settings…"]
        // The pointer to the title bar first: a tooltip left where an earlier
        // test's pointer stopped can sit over the sidebar's foot.
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.02)).hover()
        XCTAssertTrue(settings.satisfies(within: 5) { $0.isHittable })
        XCTAssertLessThanOrEqual(settings.frame.maxY, bar.frame.minY + 1)
        checkBar(bar, in: app.windows.firstMatch.frame)
        var previous: XCUIElement?
        for screen in Self.screens where sidebar.staticTexts[screen].exists {
            sidebar.staticTexts[screen].click()
            let detail = app.descendants(matching: .any)["Detail"]
            XCTAssertTrue(detail.appears(within: 5), screen)
            // Wait until the last screen's first element has gone, so the
            // checks read this screen and not the one it replaced.
            if let previous {
                XCTAssertTrue(previous.disappears(within: 5))
            }
            // A second for what a screen reads as it shows (the journal's
            // days, the progress figures) to arrive: the checks measure what
            // it lays out, and no screen says its reads are done.
            sleep(1)
            previous = Self.marker(in: detail)
            XCTAssertLessThanOrEqual(
                detail.frame.maxY, bar.frame.minY + 1, "\(screen) is laid out under the player bar")
            // The screen itself inside the window: a screen wider than the
            // window pushes the whole split view, sidebar too, past its edge.
            let window = app.windows.firstMatch.frame.insetBy(dx: -1, dy: 0)
            XCTAssertTrue(
                detail.frame.minX >= window.minX && detail.frame.maxX <= window.maxX,
                "\(screen) is wider than the window (\(detail.frame) in \(window)); widest: "
                    + Self.widest(in: detail))
            checkContents(of: detail, named: screen)
        }
    }

    /// An element only this screen shows: its first text with words in it.
    @MainActor
    fileprivate static func marker(in detail: XCUIElement) -> XCUIElement? {
        guard let snapshot = try? detail.snapshot(),
            let label = Self.elements(in: snapshot)
                .first(where: { $0.elementType == .staticText && $0.label.count > 3 })?.label
        else { return nil }
        return detail.staticTexts[label].firstMatch
    }

    /// Nothing past the screen's left or right edge, and no text much
    /// taller than it is wide (a column squeezed to a word or a letter a
    /// line). Read from one snapshot of the screen: asking for each
    /// element's frame and label one by one took minutes on a screen of
    /// knobs and pedals.
    @MainActor
    fileprivate func checkContents(of detail: XCUIElement, named screen: String) {
        guard let snapshot = try? detail.snapshot() else {
            return XCTFail("\(screen) could not be read")
        }
        let edges = snapshot.frame.insetBy(dx: -1, dy: 0)
        for element in Self.elements(in: snapshot) {
            let frame = element.frame
            guard frame.width > 0, frame.height > 0 else { continue }
            let name = "\(screen): \(element.elementType) '\(element.label)'"
            XCTAssertTrue(
                frame.minX >= edges.minX && frame.maxX <= edges.maxX,
                "\(name) spills past the window's edge (\(frame))")
            let words = element.label + ((element.value as? String) ?? "")
            if element.elementType == .staticText, !words.isEmpty {
                XCTAssertFalse(
                    frame.height > 60 && frame.height > frame.width * 3,
                    "\(name) is squeezed into a narrow column (\(frame))")
            }
        }
    }

    /// Nothing in the player bar past the window's left or right edge.
    @MainActor
    fileprivate func checkBar(_ bar: XCUIElement, in window: CGRect) {
        guard let snapshot = try? bar.snapshot() else {
            return XCTFail("the bar could not be read")
        }
        let edges = window.insetBy(dx: -1, dy: 0)
        for element in Self.elements(in: snapshot) where element.frame.width > 0 {
            XCTAssertTrue(
                element.frame.minX >= edges.minX && element.frame.maxX <= edges.maxX,
                "the bar's \(element.elementType) '\(element.label)' spills past the window (\(element.frame))"
            )
        }
    }

    /// Every element under `snapshot`, depth first.
    @MainActor
    fileprivate static func elements(
        in snapshot: any XCUIElementSnapshot
    ) -> [any XCUIElementSnapshot] {
        snapshot.children.flatMap { [$0] + elements(in: $0) }
    }

    /// The widest few elements on a screen, to name what holds it open
    /// when it doesn't fit (a CI run at 1x keeps no screenshots of this).
    /// Read from one snapshot: element by element took over two minutes
    /// on the Theory page, near the test's time allowance.
    @MainActor
    fileprivate static func widest(in screen: XCUIElement) -> String {
        guard let snapshot = try? screen.snapshot() else { return "(could not be read)" }
        return elements(in: snapshot)
            .filter { $0.frame.width > 200 }
            .sorted { $0.frame.width > $1.frame.width }
            .prefix(4)
            .map { "\($0.label.isEmpty ? $0.identifier : $0.label) \(Int($0.frame.width))" }
            .joined(separator: ", ")
    }
}

/// A session's steps, for the bar's checks along them.
extension LayoutUITests {
    /// ⌘→ to step `number`, waiting for its title.
    @MainActor
    fileprivate func step(
        to number: Int, in app: XCUIApplication, bar: XCUIElement,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        app.typeKey(.rightArrow, modifierFlags: .command)
        XCTAssertTrue(
            Self.title(of: number, in: bar).appears(within: 5), "step \(number)", file: file,
            line: line)
    }

    /// The bar's forms as `first`'s on step `number`, through its first
    /// second, for a form that changes a beat after the step shows, as
    /// the song loads.
    @MainActor
    fileprivate func checkForms(
        of bar: XCUIElement, against first: BarForms, on number: Int,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        var differences: [String] = []
        let held = bar.keeps(for: 1) { bar in
            differences = bar.exists ? BarForms(of: bar).differences(from: first) : ["no bar"]
            return differences.isEmpty
        }
        XCTAssertTrue(
            held, "on step \(number), the bar's forms as on the first: \(differences)",
            file: file, line: line)
    }

    /// The display's title on step `number`, which macOS gives as its
    /// label or its value.
    @MainActor
    fileprivate static func title(of number: Int, in bar: XCUIElement) -> XCUIElement {
        bar.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Step \(number) of ",
                "Step \(number) of ")
        ).firstMatch
    }

    /// How many steps the session has, read from the display's title.
    @MainActor
    fileprivate static func stepCount(in bar: XCUIElement) -> Int? {
        let heading = Self.title(of: 1, in: bar)
        guard heading.appears(within: 5) else { return nil }
        let words = [heading.label, heading.value as? String ?? ""].first {
            $0.hasPrefix("Step 1 of ")
        }
        return words.flatMap { Int($0.dropFirst("Step 1 of ".count).prefix(while: \.isNumber)) }
    }
}

/// What a session's bar shows that stepping mustn't change: the song's
/// volume's form, where the click and the rig's button are, the guitar's
/// level beside the rig, and where Stop, Previous and the button onward
/// are, Next Step or, on the last step, Finish and Save in its place.
private struct BarForms {
    let volumeIsASlider: Bool
    let clickAt: CGFloat
    let rig: CGRect
    let showsTheLevel: Bool
    let stop: CGRect
    let previous: CGRect
    let onward: CGRect

    @MainActor
    init(of bar: XCUIElement) {
        volumeIsASlider = bar.sliders["Song volume"].exists
        clickAt =
            bar.buttons.matching(
                NSPredicate(format: "label IN %@", ["Start the Click", "Stop the Click"])
            ).firstMatch.frame.minX
        rig = bar.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Rig '")).firstMatch.frame
        showsTheLevel = bar.progressIndicators["Guitar input level"].exists
        stop = bar.buttons["Stop Session"].frame
        previous = bar.buttons["Previous Step"].frame
        onward =
            bar.buttons.matching(
                NSPredicate(format: "label IN %@", ["Next Step", "Finish and Save"])
            ).firstMatch.frame
    }

    /// What differs from `first`, in words; none where nothing moved.
    func differences(from first: BarForms) -> [String] {
        var differences: [String] = []
        if volumeIsASlider != first.volumeIsASlider {
            differences.append("the song's volume \(volumeIsASlider ? "a slider" : "a button")")
        }
        if showsTheLevel != first.showsTheLevel {
            differences.append(
                showsTheLevel ? "the guitar's level shown" : "the guitar's level gone")
        }
        let edges = [
            Edge("the click's leading edge", clickAt, was: first.clickAt),
            Edge("the rig's leading edge", rig.minX, was: first.rig.minX),
            Edge("the rig's trailing edge", rig.maxX, was: first.rig.maxX),
            Edge("Stop's leading edge", stop.minX, was: first.stop.minX),
            Edge("Stop's trailing edge", stop.maxX, was: first.stop.maxX),
            Edge("Previous's leading edge", previous.minX, was: first.previous.minX),
            Edge("Previous's trailing edge", previous.maxX, was: first.previous.maxX),
            Edge("the onward button's leading edge", onward.minX, was: first.onward.minX),
            Edge("the onward button's trailing edge", onward.maxX, was: first.onward.maxX),
        ]
        return differences + edges.filter(\.moved).map(\.description)
    }

    /// An edge of a control, where it is and where it was on the first
    /// step.
    private struct Edge: CustomStringConvertible {
        let name: String
        let now: CGFloat
        let was: CGFloat

        init(_ name: String, _ now: CGFloat, was: CGFloat) {
            self.name = name
            self.now = now
            self.was = was
        }

        var moved: Bool { abs(now - was) > 0.5 }
        var description: String { "\(name) at \(now), not \(was)" }
    }
}
