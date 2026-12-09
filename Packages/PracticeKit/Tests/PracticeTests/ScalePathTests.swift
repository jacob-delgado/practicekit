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

    @Test func anOpenPositionScaleIsReadBackFromItsID() {
        // Arrange
        let gMajor = ScaleStep(Scale(key: PitchClass(7), type: .major), .open)

        // Act & Assert
        #expect(ScaleStep(id: gMajor.id) == gMajor)
    }

    @Test(arguments: ["", "9-minorPentatonic", "x-major-1", "9-flamenco-1", "9-major-high"])
    func anIDThatNamesNoScaleReadsAsNone(id: String) {
        // Act & Assert
        #expect(ScaleStep(id: id) == nil)
    }

    @Test func theFirstScaleIsTheAMinorPentatonicBox() throws {
        // Act
        let first = try #require(ScalePath.current(passed: []))

        // Assert
        #expect(first.title == "A minor pentatonic, position 1")
        #expect(first.id == "9-minorPentatonic-1")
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

    @Test func reviewComesOnDaySevenWithTheScaleSeenLongestAgo() throws {
        // Arrange
        let (reviewDay, otherDay) = try Self.days()
        let path = ScalePath.beginner
        let lastSeen = [path[0].id: reviewDay - 3 * 86_400, path[1].id: reviewDay - 20 * 86_400]

        // Act
        let review = ScalePath.review(lastSeen: lastSeen, on: reviewDay, calendar: Self.calendar)
        let notToday = ScalePath.review(lastSeen: lastSeen, on: otherDay, calendar: Self.calendar)

        // Assert
        #expect(review == path[1])
        #expect(notToday == nil)
    }

    @Test func onDaySevenTheDayIsAReviewAndOtherwiseTheNextToLearn() throws {
        // Arrange: the first scale passed
        let (reviewDay, otherDay) = try Self.days()
        let path = ScalePath.beginner
        let lastSeen = [path[0].id: reviewDay - 3 * 86_400]

        // Act
        let review = ScalePath.forDay(lastSeen: lastSeen, on: reviewDay, calendar: Self.calendar)
        let learn = ScalePath.forDay(lastSeen: lastSeen, on: otherDay, calendar: Self.calendar)

        // Assert
        #expect(review == .review(path[0]))
        #expect(learn == .learn(path[1]))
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

    @Test func theScaleSeenLongestAgoIsThePathsOwnWhateverTheDay() throws {
        // Arrange: every scale passed, the second seen longest ago, and a
        // scale off the path older still
        let (_, otherDay) = try Self.days()
        let path = ScalePath.beginner
        var lastSeen = Dictionary(uniqueKeysWithValues: path.map { ($0.id, otherDay - 86_400) })
        lastSeen[path[1].id] = otherDay - 9 * 86_400
        lastSeen[ScaleStep(Scale(key: PitchClass(2), type: .major), .number(1)).id] =
            otherDay - 40 * 86_400

        // Act
        let longestAgo = ScalePath.seenLongestAgo(lastSeen: lastSeen)

        // Assert
        #expect(longestAgo == path[1])
    }

    @Test func nothingPassedMeansNothingToReview() throws {
        // Arrange
        let (reviewDay, _) = try Self.days()

        // Act & Assert
        #expect(ScalePath.review(lastSeen: [:], on: reviewDay, calendar: Self.calendar) == nil)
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
            "Now one note a click at 80 BPM: only runs at 80 BPM or faster count. Start slower if you need to, and after 5 clean in a row go 5 BPM faster: right comes before fast."
        ),
        (
            ScaleType.minorPentatonic, GatePart?.some(.twoNotesPerClick),
            "Now two notes a click at 60 BPM, each pair even: only runs at 60 BPM or faster count."
        ),
        (
            ScaleType.minorPentatonic, GatePart?.some(.eyesClosed),
            "Now with your eyes closed, relaxed and even: a run at any tempo counts."
        ),
        (
            ScaleType.minorPentatonic, GatePart?.none,
            "One note a click at 80 BPM, then two a click at 60, then a run with your eyes closed."
        ),
        (
            ScaleType.mixolydian, GatePart?.some(.shape),
            "One note a click at 80 BPM, then two a click at 60. Runs at 60 BPM or faster count toward the shape, so start there if you need to: right comes before fast."
        ),
        (
            ScaleType.mixolydian, GatePart?.some(.ear),
            "One note a click at 80 BPM, then two a click at 60. Runs at 60 BPM or faster count toward the shape, so start there if you need to: right comes before fast."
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
                == "Sound: one minute over the backing chords and the drone, landing on F over the G chord, ending each phrase on G."
        )
    }

    @Test func aModesEarNamesBothScales() {
        // Act
        let words = Self.mixolydian.describe(.ear)

        // Assert
        #expect(
            words
                == "Ear: tell G major from G Mixolydian over a drone, 4 of 5 right. The app checks it."
        )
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

    @Test func aScaleIsPracticedInThePathsOwnShape() {
        // Arrange
        let gMixolydian = Scale(key: PitchClass(7), type: .mixolydian)
        let cSharpMixolydian = Scale(key: PitchClass(1), type: .mixolydian)

        // Act
        let onThePath = ScalePath.step(practicing: gMixolydian)
        let offThePath = ScalePath.step(practicing: cSharpMixolydian)

        // Assert: G Mixolydian is open on the path, so its gate counts there
        #expect(onThePath == ScaleStep(gMixolydian, .open))
        #expect(offThePath == ScaleStep(cSharpMixolydian, .number(1)))
    }

    @Test(arguments: [
        (7, Mode.mixolydian, "Your path brings it after G major."),
        (1, Mode.mixolydian, "Your path drills it from G, after G major."),
        (9, Mode.dorian, "Your path brings it after A natural minor."),
        (2, Mode.dorian, "Your path drills it from A, after A natural minor."),
    ])
    func aModeSaysWhereThePathBringsIt(home: Int, mode: Mode, place: String) {
        // Act & Assert
        #expect(ScalePath.place(of: ModalScale(home: PitchClass(home), mode: mode)) == place)
    }

    @Test(arguments: [Mode.locrian, .ionian, .aeolian])
    func onlyADrilledModeHasAPlace(mode: Mode) {
        // Act & Assert: Ionian is major itself, not a mode after it
        #expect(ScalePath.place(of: ModalScale(home: PitchClass(7), mode: mode)) == nil)
    }
}
