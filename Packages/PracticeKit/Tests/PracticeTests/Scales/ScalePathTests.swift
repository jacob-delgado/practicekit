import Foundation
import Practice
import Testing
import Theory

struct ScalePathTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// The first day-7 (loosening) day on or after the epoch, and a day that is not.
    private static func days() throws -> (review: Date, other: Date) {
        let dates = (0..<7).map { Date(timeIntervalSince1970: Double($0) * 86_400) }
        let review = try #require(
            dates.first { WarmUp.exercise(on: $0, calendar: calendar) == .loosening })
        return (review, review + 86_400)
    }

    @Test func everyScaleOnThePathIsReadBackFromItsID() {
        // Act
        let read = ScalePath.beginner.map { ScaleStep(id: $0.id) }

        // Assert
        #expect(read == ScalePath.beginner)
    }

    @Test(arguments: [
        (
            ScaleStep(Scale(key: PitchClass(9), type: .minorPentatonic), .number(1)),
            "Box 1, frets 5 to 8"
        ),
        (ScaleStep(Scale(key: PitchClass(9), type: .blues), .number(2)), "Box 2, frets 7 to 11"),
        (
            ScaleStep(Scale(key: PitchClass(7), type: .majorPentatonic), .number(1)),
            "Position 1, frets 2 to 5 (the minor pentatonic's box 2 shape)"
        ),
        (
            ScaleStep(Scale(key: PitchClass(7), type: .majorPentatonic), .number(5)),
            "Position 5, frets 12 to 15 (the minor pentatonic's box 1 shape)"
        ),
        (ScaleStep(Scale(key: PitchClass(7), type: .major), .open), "Open position"),
    ])
    func aStepSaysWhereOnTheNeckItSits(step: ScaleStep, place: String) {
        // Act
        let said = step.placeOnTheNeck

        // Assert
        #expect(said == place)
    }

    @Test(arguments: [
        (
            ScaleStep(Scale(key: PitchClass(9), type: .minorPentatonic), .number(1)),
            "box 1, frets 5 to 8"
        ),
        (ScaleStep(Scale(key: PitchClass(7), type: .major), .open), "open position, frets 0 to 4"),
    ])
    func aStepSaysItsShapeAndFretsInASentence(step: ScaleStep, place: String) {
        // Act
        let said = step.placeSaid

        // Assert
        #expect(said == place)
    }

    @Test func aSevenNoteScalesPositionIsNoBox() {
        // Arrange
        let step = ScaleStep(Scale(key: PitchClass(0), type: .major), .number(1))

        // Act
        let said = step.placeOnTheNeck

        // Assert
        #expect(said.hasPrefix("Position 1, frets "))
    }

    @Test func anOpenPositionScaleIsReadBackFromItsID() {
        // Arrange
        let gMajor = ScaleStep(Scale(key: PitchClass(7), type: .major), .open)

        // Act & Assert
        #expect(ScaleStep(id: gMajor.id) == gMajor)
    }

    /// Every scale has five positions; a seven-note scale's sixth and
    /// seventh, from before they were built on the boxes, name none.
    @Test(arguments: [
        "", "9-minorPentatonic", "x-major-1", "9-flamenco-1", "9-major-high", "9-naturalMinor-6",
        "0-major-7", "9-minorPentatonic-0",
    ])
    func anIDThatNamesNoScaleReadsAsNone(id: String) {
        // Act & Assert
        #expect(ScaleStep(id: id) == nil)
    }

    @Test func theFirstScaleIsTheAMinorPentatonicBox() throws {
        // Act
        let first = try #require(ScalePath.current(passed: []))

        // Assert
        #expect(first.title == "A minor pentatonic, box 1")
        #expect(first.id == "9-minorPentatonic-1")
    }

    /// In a sentence the position is set apart without a comma, which
    /// would run into the words after it.
    @Test func aStepsTitleInASentenceSetsThePositionApart() throws {
        // Arrange
        let first = try #require(ScalePath.current(passed: []))

        // Act
        let title = first.titleInASentence

        // Assert
        #expect(title == "A minor pentatonic (box 1)")
    }

    @Test func aPassedScaleMovesThePathOn() throws {
        // Arrange
        let first = try #require(ScalePath.beginner.first)

        // Act
        let next = ScalePath.current(passed: [first.id])

        // Assert
        #expect(next == ScalePath.beginner[1])
        #expect(next?.title == "E minor pentatonic, open position")
    }

    @Test func thePathEndsWhenEveryScaleIsPassed() {
        // Act & Assert
        #expect(ScalePath.current(passed: Set(ScalePath.beginner.map(\.id))) == nil)
    }

    @Test func eachModeFollowsTheScaleOnItsHomeInTheSameShape() throws {
        // Act
        let path = ScalePath.beginner
        let modes = path.enumerated().filter { $0.element.scale.type.mode != nil }

        // Assert: after the pentatonic boxes, most played first, each once
        // its home's major or minor is known in that shape
        #expect(modes.map(\.element.scale.type) == [.mixolydian, .dorian, .lydian, .phrygian])
        let lastBox = try #require(path.lastIndex { $0.scale.type == .minorPentatonic })
        for (index, step) in modes {
            let yardstick: ScaleType =
                step.scale.type.mode?.isMajor == true ? .major : .naturalMinor
            let known = path[..<index].contains {
                $0.scale == Scale(key: step.scale.key, type: yardstick)
                    && $0.position == step.position
            }
            #expect(index > lastBox && known, "\(step.title)")
        }
    }

    @Test func everyScaleOnThePathIsDifferent() {
        // Act & Assert
        #expect(Set(ScalePath.beginner.map(\.id)).count == ScalePath.beginner.count)
    }

    /// `step` passed long before `date`, past its checks, and last
    /// reviewed `seenDaysAgo` days before it, if it has been.
    private static func passed(
        _ step: ScaleStep, daysBefore date: Date, seen seenDaysAgo: Int? = nil
    ) -> ScaleHistory {
        ScaleHistory(
            scaleID: step.id, passedAt: date - 60 * 86_400,
            reviewedAt: seenDaysAgo.map { date - Double($0) * 86_400 }, coldRuns: [])
    }

    @Test func reviewComesOnDaySevenWithTheScaleSeenLongestAgo() throws {
        // Arrange
        let (reviewDay, otherDay) = try Self.days()
        let path = ScalePath.beginner
        let histories = [
            Self.passed(path[0], daysBefore: reviewDay, seen: 3),
            Self.passed(path[1], daysBefore: reviewDay, seen: 20),
        ]

        // Act
        let review = ScalePath.review(histories, on: reviewDay, calendar: Self.calendar)
        let notToday = ScalePath.review(histories, on: otherDay, calendar: Self.calendar)

        // Assert
        #expect(review == path[1])
        #expect(notToday == nil)
    }

    @Test func onDaySevenTheDayIsAReviewAndOtherwiseTheNextToLearn() throws {
        // Arrange: the first scale passed
        let (reviewDay, otherDay) = try Self.days()
        let path = ScalePath.beginner
        let histories = [Self.passed(path[0], daysBefore: reviewDay)]

        // Act
        let review = ScalePath.forDay(histories, on: reviewDay, calendar: Self.calendar)
        let learn = ScalePath.forDay(histories, on: otherDay, calendar: Self.calendar)

        // Assert
        #expect(review == .review(path[0]))
        #expect(learn == .learn(path[1]))
    }

    @Test func aScaleStillInItsChecksWaitsForTheWeeklyTurn() throws {
        // Arrange: the first scale passed two days before the review day
        let (reviewDay, _) = try Self.days()
        let path = ScalePath.beginner
        let histories = [
            ScaleHistory(
                scaleID: path[0].id, passedAt: reviewDay - 2 * 86_400, reviewedAt: nil,
                coldRuns: [])
        ]

        // Act
        let day = ScalePath.forDay(histories, on: reviewDay, calendar: Self.calendar)

        // Assert
        #expect(day == .learn(path[1]))
    }

    @Test func aScaleThatSlippedIsLearnedAgainBeforeTheNextOnThePath() throws {
        // Arrange: the path's first two passed, and a scale off the path
        // missed twice in a row, so it is passed no longer
        let (_, otherDay) = try Self.days()
        let path = ScalePath.beginner
        let dMajor = ScaleStep(Scale(key: PitchClass(2), type: .major), .number(1))
        let missed = [
            ScaleHistory.ColdRun(at: otherDay - 3 * 86_400, isClean: false),
            ScaleHistory.ColdRun(at: otherDay - 86_400, isClean: false),
        ]
        let histories = [
            Self.passed(path[0], daysBefore: otherDay), Self.passed(path[1], daysBefore: otherDay),
            ScaleHistory(scaleID: dMajor.id, passedAt: nil, reviewedAt: nil, coldRuns: missed),
        ]

        // Act
        let day = ScalePath.forDay(histories, on: otherDay, calendar: Self.calendar)

        // Assert
        #expect(day == .learn(dMajor))
    }

    @Test(arguments: 0..<7)
    func theNextReviewDayIsTheFirstLooseningDayFromToday(offset: Int) throws {
        // Arrange
        let (reviewDay, _) = try Self.days()
        let today = reviewDay + Double(offset) * 86_400 + 3_600

        // Act
        let next = ScalePath.nextReviewDay(from: today, calendar: Self.calendar)

        // Assert: that day itself, else the one a week on
        #expect(next == (offset == 0 ? reviewDay : reviewDay + 7 * 86_400))
    }

    @Test func theReviewDayIsTheSameDayOfTheWeekEachWeek() throws {
        // Arrange
        let (reviewDay, _) = try Self.days()
        let weeksLater = reviewDay + 30 * 7 * 86_400

        // Act
        let first = ScalePath.nextReviewDay(from: reviewDay, calendar: Self.calendar)
        let later = ScalePath.nextReviewDay(from: weeksLater - 86_400, calendar: Self.calendar)

        // Assert
        #expect(
            Self.calendar.component(.weekday, from: first)
                == Self.calendar.component(.weekday, from: later))
        #expect(WarmUp.exercise(on: later, calendar: Self.calendar) == .loosening)
    }

    @Test func theScaleSeenLongestAgoMayBeOneOffThePath() throws {
        // Arrange: every scale passed, the second seen longest ago of the
        // path's, and a scale off the path, chosen on Today, older still
        let (_, otherDay) = try Self.days()
        let path = ScalePath.beginner
        let dMajor = ScaleStep(Scale(key: PitchClass(2), type: .major), .number(1))
        let histories =
            path.enumerated().map {
                Self.passed($0.element, daysBefore: otherDay, seen: $0.offset == 1 ? 9 : 1)
            } + [Self.passed(dMajor, daysBefore: otherDay, seen: 40)]

        // Act
        let longestAgo = ScalePath.seenLongestAgo(histories, on: otherDay, calendar: Self.calendar)

        // Assert
        #expect(longestAgo == dMajor)
    }

    @Test func nothingPassedMeansNothingToReview() throws {
        // Arrange
        let (reviewDay, _) = try Self.days()

        // Act & Assert
        #expect(ScalePath.review([], on: reviewDay, calendar: Self.calendar) == nil)
    }

    @Test func aScalesGateHasThreePartsAtItsTempos() {
        // Arrange
        let step = ScaleStep(Scale(key: PitchClass(9), type: .minorPentatonic), .number(1))

        // Act & Assert
        #expect(step.gate.map(\.tempoBPM) == [80, 60, nil])
    }
}

struct ScaleGateTests {
    @Test(arguments: [
        (
            ScaleType.minorPentatonic, GatePart?.some(.oneNotePerClick),
            "Start slower if you need to: under 80 BPM, count 5 clean in a row yourself, then go 5 BPM faster. Right comes before fast."
        ),
        (
            ScaleType.minorPentatonic, GatePart?.some(.twoNotesPerClick),
            "Two notes per click at 60 BPM is 120 notes a minute, faster than one per click at 80: keep each pair even. Under 60, count 5 clean in a row yourself, then go 5 BPM faster."
        ),
        (
            ScaleType.minorPentatonic, GatePart?.some(.eyesClosed),
            "Close your eyes and let your fingers find the shape, at whatever tempo keeps every note even."
        ),
        (
            ScaleType.minorPentatonic, GatePart?.none,
            "One note per click at 80 BPM, then two per click at 60 (120 notes a minute, so faster), then a run with your eyes closed."
        ),
        (
            ScaleType.mixolydian, GatePart?.some(.shape),
            "Aim for one note per click at 80 BPM, then two per click at 60 (120 notes a minute, so faster). Start at 60 if you need to: right comes before fast."
        ),
        (
            ScaleType.mixolydian, GatePart?.some(.ear),
            "Aim for one note per click at 80 BPM, then two per click at 60 (120 notes a minute, so faster). Start at 60 if you need to: right comes before fast."
        ),
    ])
    func theClickAdviceFollowsThePartBeingPlayed(type: ScaleType, part: GatePart?, advice: String) {
        // Arrange
        let step = ScaleStep(Scale(key: PitchClass(7), type: type), .number(1))

        // Act & Assert
        #expect(step.clickAdvice(during: part) == advice)
    }

    @Test func aScalesGateIsItsRunsAtEightyAndSixtyThenEyesClosed() {
        // Arrange
        let step = ScaleStep(Scale(key: PitchClass(9), type: .minorPentatonic), .number(1))

        // Act & Assert
        #expect(step.gate == [.oneNotePerClick, .twoNotesPerClick, .eyesClosed])
    }

    @Test(arguments: [ScaleType.mixolydian, .dorian, .lydian, .phrygian])
    func aModesGateIsItsShapeItsSoundAndTheEar(type: ScaleType) {
        // Arrange
        let step = ScaleStep(Scale(key: PitchClass(7), type: type), .number(1))

        // Act & Assert
        #expect(step.gate == [.shape, .sound, .ear])
    }

    @Test func aModesShapeIsPlayedAtTheScalesTempos() {
        // Act & Assert: the click starts at 80, the first run's tempo
        #expect(GatePart.shape.tempoBPM == 80)
        #expect(GatePart.sound.tempoBPM == nil)
    }
}

struct GateWordsTests {
    private static let mixolydian = ScaleStep(
        Scale(key: PitchClass(7), type: .mixolydian), .number(1))

    @Test func aModesSoundLandsOnTheNoteThatMakesIt() {
        // Act
        let words = Self.mixolydian.describe(.sound)

        // Assert
        #expect(
            words
                == "Sound: one minute over the backing chords and the drone: lean on F over the G chord; end each phrase on G."
        )
    }

    @Test func aModesEarNamesBothScales() {
        // Act
        let words = Self.mixolydian.describe(.ear)

        // Assert
        #expect(
            words
                == "Ear: tell G major from G Mixolydian over a drone, 9 of 10 right. The app checks it."
        )
    }

    @Test func aModeOnASharpHomeNamesItsMinorAsItSpellsHome() throws {
        // Arrange: D♯ Phrygian, whose minor the chooser writes E♭ minor
        let phrygian = ScaleStep(
            Scale(key: try #require(PitchClass(name: "D♯")), type: .phrygian), .number(1))

        // Act
        let ear = phrygian.describe(.ear)
        let sound = phrygian.describe(.sound)

        // Assert: one home, and E♯ said as it's played
        #expect(ear.hasPrefix("Ear: tell D♯ natural minor from D♯ Phrygian over a drone"))
        #expect(sound.contains("lean on E over"))
    }

    @Test func aModesSoundSaysWhereANoteOnAWhiteKeysNeighborIsPlayed() throws {
        // Arrange
        let dorian = ScaleStep(
            Scale(key: try #require(PitchClass(name: "G♯")), type: .dorian), .number(1))

        // Act
        let sound = dorian.describe(.sound)

        // Assert
        #expect(sound.contains("lean on E♯ (played as F) over"))
    }

    @Test func aScalesPartsSayWhatToPlay() {
        // Arrange
        let step = ScaleStep(Scale(key: PitchClass(9), type: .minorPentatonic), .number(1))

        // Act & Assert
        #expect(step.describe(.oneNotePerClick) == GatePart.oneNotePerClick.title)
    }
}

struct GateProgressTests {
    private static let week = DateInterval(
        start: Date(timeIntervalSince1970: 1_796_342_400), duration: 7 * 86_400)
    private static let day = 86_400.0
    private static let first = ScalePath.beginner[0]
    private static let second = ScalePath.beginner[1]

    private static func passes(_ parts: [GatePart], of step: ScaleStep, at date: Date) -> [GatePass]
    {
        parts.map { GatePass(scaleID: step.id, part: $0.rawValue, at: date) }
    }

    @Test func aWeekWithAPassShowsThatScalesPartsPassedByItsEnd() {
        // Arrange: one part the week before, one in it, one after it
        let passes =
            Self.passes([.oneNotePerClick], of: Self.first, at: Self.week.start - Self.day)
            + Self.passes([.twoNotesPerClick], of: Self.first, at: Self.week.start + Self.day)
            + Self.passes([.eyesClosed], of: Self.first, at: Self.week.end + Self.day)

        // Act
        let progress = ScalePath.gateProgress(in: Self.week, passes: passes)

        // Assert
        #expect(progress == GateProgress(step: Self.first, partsPassed: 2))
        #expect(progress?.parts == 3)
    }

    @Test func aScalePassedInTheWeekShowsItsWholeGate() {
        // Arrange
        let passes = Self.passes(
            [.oneNotePerClick, .twoNotesPerClick, .eyesClosed], of: Self.first,
            at: Self.week.start + Self.day)

        // Act
        let progress = ScalePath.gateProgress(in: Self.week, passes: passes)

        // Assert
        #expect(progress == GateProgress(step: Self.first, partsPassed: 3))
    }

    @Test func aWeekWithoutAPassShowsTheNextScaleToLearn() {
        // Arrange: the first scale passed the week before
        let passes = Self.passes(
            [.oneNotePerClick, .twoNotesPerClick, .eyesClosed], of: Self.first,
            at: Self.week.start - Self.day)

        // Act
        let progress = ScalePath.gateProgress(in: Self.week, passes: passes)

        // Assert
        #expect(progress == GateProgress(step: Self.second, partsPassed: 0))
    }

    @Test func aScaleThatSlippedShowsItsPartsLeftUntilPassedAgain() {
        // Arrange: the first scale passed the week before, its first part
        // put back to pass again on the week's first day
        let passes = Self.passes(
            [.oneNotePerClick, .twoNotesPerClick, .eyesClosed], of: Self.first,
            at: Self.week.start - Self.day)
        let slip = GatePass(
            scaleID: Self.first.id, part: GatePart.oneNotePerClick.rawValue, at: Self.week.start)

        // Act
        let progress = ScalePath.gateProgress(in: Self.week, passes: passes, slips: [slip])

        // Assert: still the first, at 2 of 3, not the next at 0
        #expect(progress == GateProgress(step: Self.first, partsPassed: 2))
    }

    @Test func aSlippedPartPassedAgainCountsAgain() {
        // Arrange: slipped on the week's first day, passed again the next
        let passes =
            Self.passes(
                [.oneNotePerClick, .twoNotesPerClick, .eyesClosed], of: Self.first,
                at: Self.week.start - Self.day)
            + Self.passes([.oneNotePerClick], of: Self.first, at: Self.week.start + Self.day)
        let slip = GatePass(
            scaleID: Self.first.id, part: GatePart.oneNotePerClick.rawValue, at: Self.week.start)

        // Act
        let progress = ScalePath.gateProgress(in: Self.week, passes: passes, slips: [slip])

        // Assert
        #expect(progress == GateProgress(step: Self.first, partsPassed: 3))
    }

    @Test func aScaleIsPracticedInThePathsOwnShape() {
        // Arrange
        let gMixolydian = Scale(key: PitchClass(7), type: .mixolydian)
        let cSharpMixolydian = Scale(key: PitchClass(1), type: .mixolydian)

        // Act
        let onThePath = ScalePath.step(practicing: gMixolydian, passed: [])
        let offThePath = ScalePath.step(practicing: cSharpMixolydian, passed: [])

        // Assert: G Mixolydian is open on the path, so its gate counts
        // there; C♯ Mixolydian, off it, in its lowest shape
        #expect(onThePath == ScaleStep(gMixolydian, .open))
        #expect(offThePath == ScaleStep(cSharpMixolydian, .open))
    }

    @Test(arguments: [
        (Scale(key: PitchClass(9), type: .mixolydian), ScalePosition.open),
        (Scale(key: PitchClass(1), type: .major), .number(3)),
        (Scale(key: PitchClass(6), type: .majorPentatonic), .number(1)),
        (Scale(key: PitchClass(5), type: .phrygian), .number(1)),
    ])
    func aScaleOffThePathStartsInItsLowestShape(scale: Scale, lowest: ScalePosition) {
        // Act
        let step = ScalePath.step(practicing: scale, passed: [])

        // Assert: the open position, one finger a fret; else, where a
        // numbered shape plays the open position's notes, that shape
        #expect(step == ScaleStep(scale, lowest))
    }

    /// Off the path, a scale starts in a shape the person passed its major
    /// or minor in: a numbered one moves to any home, the open one only
    /// stays on its own.
    @Test(arguments: [
        (Scale(key: PitchClass(2), type: .mixolydian), Scale(key: PitchClass(0), type: .major)),
        (Scale(key: PitchClass(4), type: .dorian), Scale(key: PitchClass(9), type: .naturalMinor)),
    ])
    func aScaleOffThePathStartsInAShapeItsMajorOrMinorWasPassedIn(scale: Scale, known: Scale) {
        // Arrange: its major or minor passed in position 1, not its lowest
        let passed: Set = [ScaleStep(known, .number(1)).id]

        // Act
        let fresh = ScalePath.step(practicing: scale, passed: [])
        let step = ScalePath.step(practicing: scale, passed: passed)

        // Assert
        #expect(fresh.position != .number(1))
        #expect(step == ScaleStep(scale, .number(1)))
    }

    @Test func anOpenShapePassedOnAnotherHomeIsntOneThePersonKnows() {
        // Arrange: G major passed open; D major's open shape is another
        let dMixolydian = Scale(key: PitchClass(2), type: .mixolydian)
        let passed: Set = [ScaleStep(Scale(key: PitchClass(7), type: .major), .open).id]

        // Act
        let step = ScalePath.step(practicing: dMixolydian, passed: passed)

        // Assert
        #expect(step == ScalePath.step(practicing: dMixolydian, passed: []))
    }

    @Test(arguments: [
        (7, Mode.mixolydian, "Your scale path reaches it after G major."),
        (1, Mode.mixolydian, "Your scale path teaches Mixolydian on G, after G major."),
        (9, Mode.dorian, "Your scale path reaches it after A natural minor."),
        (2, Mode.dorian, "Your scale path teaches Dorian on A, after A natural minor."),
    ])
    func aModeSaysWhereThePathBringsIt(home: Int, mode: Mode, place: String) {
        // Act & Assert
        #expect(ScalePath.place(of: ModalScale(home: PitchClass(home), mode: mode)) == place)
    }

    @Test(arguments: [
        (
            "C♯", Mode.mixolydian,
            String?("Today writes it A♭ Mixolydian: the same notes as G♯ Mixolydian.")
        ),
        ("C♭", .dorian, "Today writes it C♯ Dorian: the same notes as D♭ Dorian."),
        ("G", .mixolydian, nil), ("F♯", .locrian, nil),
    ])
    func aModeTodayWritesTheOtherWaySaysHowTodayWritesIt(
        key: String, mode: Mode, note: String?
    ) throws {
        // Arrange
        let modal = try #require(Key(named: key)).mode(mode)

        // Act
        let written = ScalePath.writtenInToday(modal)

        // Assert
        #expect(written == note)
    }

    @Test(arguments: [Mode.locrian, .ionian, .aeolian])
    func onlyADrilledModeHasAPlace(mode: Mode) {
        // Act & Assert: Ionian is major itself, not a mode after it
        #expect(ScalePath.place(of: ModalScale(home: PitchClass(7), mode: mode)) == nil)
    }

    @Test func aModesShapeSaysTheTempoThatPassesIt() {
        // Act
        let title = GatePart.shape.title

        // Assert: counted from 60, one note per click or two
        #expect(
            title
                == "Shape: home to home and back at 60 BPM or faster, one note per click or two. Last run eyes closed, relaxed and even."
        )
    }
}
