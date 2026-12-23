import XCTest

/// A session in a UI test, played the way a person does.
extension XCUIApplication {
    /// On Today, chooses the song `name` to work on, from its picker.
    @MainActor
    func chooseSong(_ name: String) {
        let card = buttons.matching(NSPredicate(format: "label BEGINSWITH 'Song to work on today'"))
            .firstMatch
        XCTAssertTrue(card.appears(within: 10))
        card.click()
        sheets.staticTexts[name].click()
        sheets.buttons["Done"].click()
    }

    /// Picks `item` from the segments or radio buttons named `label` in the
    /// open sheet.
    @MainActor
    func pick(_ item: String, in label: String) {
        sheets.radioGroups.matching(identifier: label).firstMatch.radioButtons[item].click()
    }

    /// In Choose Scale, chooses the type whose name begins with `type`
    /// ("Major", "Mixolydian"), from Scales or Modes, as it is one of.
    @MainActor
    func chooseType(_ type: String) {
        let modes = ["Mixolydian", "Dorian", "Lydian", "Phrygian"]
        pick(modes.contains { type.hasPrefix($0) } ? "Modes" : "Scales", in: "Family")
        sheets.radioButtons.matching(NSPredicate(format: "label BEGINSWITH %@", type)).firstMatch
            .click()
    }

    /// On Today, turns on the drill whose switch is titled `title`:
    /// "Warm-up", "Scale" or "Chord changes".
    @MainActor
    func chooseDrill(_ title: String) {
        let drill = checkBoxes[title].exists ? checkBoxes[title] : switches[title]
        XCTAssertTrue(drill.appears(within: 5))
        drill.click()
    }

    /// On Today: what to work on (Song A, or none, and drills), how long,
    /// then Start Session; waits for the session to begin.
    @MainActor
    func startSession(_ length: String = "5 min", song: String? = "Song A", drills: [String] = []) {
        XCTAssertTrue(
            staticTexts["How long do you plan to practice?"].appears(within: 10))
        if let song { chooseSong(song) }
        for drill in drills { chooseDrill(drill) }
        descendants(matching: .any)[length].firstMatch.click()
        toolbars.buttons["Start Session"].click()
        XCTAssertTrue(groups["PlayerBar"].buttons["Stop Session"].appears(within: 10))
    }

    /// Chooses `type` on `home` on Today and starts a five-minute session
    /// of it.
    @MainActor
    func startSession(on home: String, _ type: String) {
        XCTAssertTrue(
            staticTexts["How long do you plan to practice?"].appears(within: 10))
        buttons["Choose Scale…"].click()
        let homes = sheets.radioGroups.matching(identifier: "Key")
        XCTAssertTrue(homes.firstMatch.appears(within: 5))
        homes.radioButtons[home].firstMatch.click()
        chooseType(type)
        sheets.buttons["Choose"].click()
        descendants(matching: .any)["5 min"].firstMatch.click()
        toolbars.buttons["Start Session"].click()
    }

    /// Stops the session from the bar and confirms: what was practiced is
    /// kept, and the summary opens.
    @MainActor
    func stopSession() {
        let stop = groups["PlayerBar"].buttons["Stop Session"]
        XCTAssertTrue(stop.appears(within: 10))
        stop.click()
        let confirm = dialogs.buttons["Stop"].exists ? dialogs.buttons["Stop"] : buttons["Stop"]
        XCTAssertTrue(confirm.appears(within: 5))
        confirm.click()
        XCTAssertTrue(sheets.buttons["Done"].appears(within: 5))
    }

    /// Steps to the last step and finishes, saving the session; the summary
    /// opens.
    @MainActor
    func finishSession() {
        let bar = groups["PlayerBar"]
        let finish = bar.buttons["Finish and Save"]
        XCTAssertTrue(bar.buttons["Stop Session"].appears(within: 10))
        for _ in 0..<20 where !finish.exists {
            typeKey(.rightArrow, modifierFlags: .command)
        }
        XCTAssertTrue(finish.appears(within: 5))
        finish.click()
        XCTAssertTrue(sheets.buttons["Done"].appears(within: 5))
    }

    /// Loops the song's section `name` from its menu in the section strip,
    /// as a person does; waits for the loop.
    @MainActor
    func loopSection(_ name: String) {
        let section = buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(name), "))
            .firstMatch
        XCTAssertTrue(section.appears(within: 10))
        section.rightClick()
        // The section's own menu, not the menu bar's.
        windows.firstMatch.menus.firstMatch.menuItems["Loop \(name)"].click()
        XCTAssertTrue(buttons["Clear Loop"].appears(within: 5))
    }

    /// The session's Focus toggle in the toolbar, whichever kind of element
    /// the system makes a toggle there.
    @MainActor
    var focusToggle: XCUIElement {
        let kinds: [XCUIElement.ElementType] = [.checkBox, .toggle, .button]
        return toolbars.descendants(matching: .any)
            .matching(
                NSPredicate(
                    format: "label == 'Focus' AND elementType IN %@", kinds.map(\.rawValue))
            )
            .firstMatch
    }

    /// Whether the toolbar's Focus toggle comes to read `isOn`, as VoiceOver
    /// says it, within five seconds.
    @MainActor
    func focusReads(on isOn: Bool) -> Bool {
        focusToggle.satisfies(within: 5) { $0.value as? Int == (isOn ? 1 : 0) }
    }

    /// Goes over to the Play screen, the rig, and waits for its Drive
    /// pedal checkbox: a screen that shows no song, so a session's step
    /// player is closed there.
    @MainActor
    func goToPlay() {
        outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(checkBoxes["Drive pedal"].appears(within: 5))
    }

    /// Deletes the separated tracks of the song `name` in Settings, then
    /// closes Settings: as a person frees space mid-session.
    @MainActor
    func deleteTracksInSettings(of name: String) {
        typeKey(",", modifierFlags: .command)
        toolbars.buttons["Library"].click()
        buttons["Delete Separated Tracks of \(name)"].click()
        buttons["Delete Separated Tracks"].click()
        windows["com_apple_SwiftUI_Settings_window"].buttons[XCUIIdentifierCloseWindow].click()
    }
}
