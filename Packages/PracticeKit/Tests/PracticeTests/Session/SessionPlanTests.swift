import Foundation
import Practice
import Testing
import Theory

struct SessionPlanTests {
    private static let song = SongFocus.whole(path: "Song A")

    /// The focuses the plans are checked against.
    private static func focuses() throws -> [PracticeFocus] {
        var songOnly = PracticeFocus()
        songOnly.choose(song)
        var scaleOnly = PracticeFocus()
        try scaleOnly.choose(.scale(.nextOnPath))
        var warmUpOnly = PracticeFocus()
        try warmUpOnly.choose(.warmUp)
        var everything = PracticeFocus()
        everything.choose(song)
        try everything.choose(.warmUp)
        try everything.choose(.scale(.nextOnPath))
        try everything.choose(.changes(.fromSong))
        return [songOnly, scaleOnly, warmUpOnly, everything]
    }

    @Test func nothingChosenOrTooShortGivesNoPlan() throws {
        // Arrange
        var scale = PracticeFocus()
        try scale.choose(.scale(.nextOnPath))

        // Act & Assert
        #expect(throws: SessionPlan.Failure.nothingChosen) {
            try SessionPlan.suggest(minutes: 10, focus: PracticeFocus())
        }
        #expect(throws: SessionPlan.Failure.tooShort(minimum: 5)) {
            try SessionPlan.suggest(minutes: 4, focus: scale)
        }
    }

    @Test func aChosenScaleAndTwoChordsAreWhatThePlanWorksOn() throws {
        // Arrange: F major, position 3, and A to D, with no song
        let scale = ScaleStep(Scale(key: PitchClass(5), type: .major), .number(3))
        let change = ChordChange(
            from: try #require(Chord(symbol: "A")), to: try #require(Chord(symbol: "D")))
        var focus = PracticeFocus()
        try focus.choose(.scale(.chosen(scale)))
        try focus.choose(.changes(.pair(change)))

        // Act
        let plan = try SessionPlan.suggest(minutes: 10, focus: focus)

        // Assert
        #expect(plan.compactMap(\.step.scaleChoice) == [.chosen(scale)])
        #expect(plan.contains { $0.step == .drill(.changes(.pair(change))) })
        #expect(plan.allSatisfy { $0.step.song == nil })
    }

    @Test(arguments: Array(5...180))
    func everyPlanAddsUpGivesEachStepAMinuteAndKeepsWhatWasChosen(minutes: Int) throws {
        for focus in try Self.focuses() {
            // Act
            let plan = try SessionPlan.suggest(minutes: minutes, focus: focus)

            // Assert
            #expect(plan.reduce(0) { $0 + $1.minutes } == minutes)
            #expect(plan.allSatisfy { $0.minutes >= 1 })
            for drill in focus.drills {
                #expect(plan.contains { $0.step == .drill(drill) })
            }
            if let song = focus.song {
                #expect(plan.contains { $0.step == .song(song) })
            } else {
                #expect(plan.allSatisfy { $0.step.song == nil && $0.kind != .review })
            }
        }
    }

    @Test func fiveMinutesOnAScaleIsThatScale() throws {
        // Arrange
        var focus = PracticeFocus()
        try focus.choose(.scale(.nextOnPath))

        // Act
        let plan = try SessionPlan.suggest(minutes: 5, focus: focus)

        // Assert
        #expect(plan.map(\.step) == [.drill(.scale(.nextOnPath))])
        #expect(plan.map(\.minutes) == [5])
    }

    @Test func fiveMinutesOnASongAndAScaleSplitsThem() throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)
        try focus.choose(.scale(.nextOnPath))

        // Act
        let plan = try SessionPlan.suggest(minutes: 5, focus: focus)

        // Assert
        #expect(plan.map(\.step) == [.drill(.scale(.nextOnPath)), .song(Self.song)])
        #expect(plan.map(\.minutes) == [2, 3])
    }

    @Test func tenMinutesOfDrillsTunesFirstAndHasNoSongSteps() throws {
        // Arrange
        var focus = PracticeFocus()
        try focus.choose(.warmUp)
        try focus.choose(.scale(.nextOnPath))

        // Act
        let plan = try SessionPlan.suggest(minutes: 10, focus: focus)

        // Assert
        #expect(plan.map(\.step) == [.tune, .drill(.warmUp), .drill(.scale(.nextOnPath))])
        #expect(plan.map(\.minutes) == [2, 3, 5])
    }

    @Test func twentyFiveMinutesOnASongIsTheFullMethodWithoutDrills() throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)

        // Act
        let plan = try SessionPlan.suggest(minutes: 25, focus: focus)

        // Assert: only what was chosen, with the method's steps around it
        #expect(
            plan.map(\.step) == [
                .tune, .hearIt(Self.song), .song(Self.song), .review, .eyesClosed(Self.song),
            ])
    }

    @Test func aSongPlayedInAnEarlierSittingIsntHeardFirstAgain() throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)

        // Act
        let plan = try SessionPlan.suggest(minutes: 25, focus: focus, songToday: .playedEarlier)

        // Assert: it's in the ear already, and its minutes go to the rest
        #expect(plan.map(\.step) == [.tune, .song(Self.song), .review, .eyesClosed(Self.song)])
        #expect(plan.map(\.minutes).reduce(0, +) == 25)
    }

    @Test(arguments: [(31, 1), (45, 1), (60, 1), (61, 2), (90, 2), (91, 3), (180, 5)])
    func longSessionsSplitIntoEvenStretchesOfAtMostHalfAnHour(minutes: Int, breaks: Int) throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)
        let rules = PracticeRules()

        // Act
        let plan = try SessionPlan.suggest(minutes: minutes, focus: focus, rules: rules)

        // Assert: the breaks split the practice into even stretches no
        // longer than the rules' longest, thirty minutes
        #expect(rules.longestStretchMinutes == 30)
        #expect(plan.filter { $0.step == .rest }.count == breaks)
        var stretch = 0
        for step in plan {
            if step.step == .rest {
                #expect(stretch <= rules.longestStretchMinutes)
                stretch = 0
            } else {
                stretch += step.minutes
            }
        }
        #expect(stretch <= rules.longestStretchMinutes)
    }

    @Test func aLongSessionTunesOnceAndClosesOnce() throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)
        try focus.choose(.warmUp)

        // Act
        let plan = try SessionPlan.suggest(minutes: 60, focus: focus)

        // Assert
        #expect(plan.first?.step == .tune)
        #expect(plan.filter { $0.step == .tune }.count == 1)
        #expect(plan.filter { $0.step == .drill(.warmUp) }.count == 1)
        #expect(plan.filter { $0.step == .song(Self.song) }.count == 2)
        #expect(plan.last?.step == .eyesClosed(Self.song))
    }

    @Test(arguments: [(30, [30]), (90, [90]), (91, [46, 45]), (120, [60, 60]), (180, [90, 90])])
    func pastAnHourAndAHalfIsTwoSittings(minutes: Int, sittings: [Int]) {
        // Act & Assert
        #expect(SessionPlan.sittings(of: minutes) == sittings)
    }

    @Test func aMiddleStretchGivesTheDrillsTimeToTheSongAndTheReview() throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)
        try focus.choose(.scale(.nextOnPath))
        try focus.choose(.changes(.fromSong))

        // Act
        let plan = try SessionPlan.suggest(minutes: 90, focus: focus)

        // Assert: the drills open and close; the middle is the song and the
        // review, which the last then leaves out, ending on the song
        let stretches = plan.split { $0.step == .rest }.map { $0.map(\.kind) }
        #expect(
            stretches == [
                [.tune, .hearIt, .scale, .song, .chordChanges],
                [.song, .review],
                [.scale, .song, .chordChanges, .eyesClosed],
            ])
    }

    @Test func withoutASongEveryStretchKeepsItsDrills() throws {
        // Arrange
        var focus = PracticeFocus()
        try focus.choose(.scale(.nextOnPath))

        // Act
        let plan = try SessionPlan.suggest(minutes: 90, focus: focus)

        // Assert
        let stretches = plan.split { $0.step == .rest }.map { $0.map(\.kind) }
        #expect(stretches.count == 3)
        #expect(stretches.allSatisfy { $0.contains(.scale) })
    }

    @Test func turningBreaksOffKeepsOneStretch() throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)
        var rules = PracticeRules()
        rules.takesBreaks = false

        // Act
        let plan = try SessionPlan.suggest(minutes: 45, focus: focus, rules: rules)

        // Assert
        #expect(!plan.contains { $0.step == .rest })
    }

    // MARK: Focus

    @Test func choosingAnotherSongDropsTheOldPart() {
        // Arrange
        var focus = PracticeFocus()
        let chorus = SongFocus.Part(id: "c", name: "Chorus", seconds: 30...60)
        focus.choose(.part(path: "Song A", chorus))

        // Act
        focus.choose(.whole(path: "Song B"))

        // Assert
        #expect(focus.song == .whole(path: "Song B"))
        #expect(focus.song?.part == nil)
    }

    @Test func noSongMeansNoSongChanges() throws {
        // Arrange
        var focus = PracticeFocus()

        // Act & Assert: the song's changes need a song, and go with it
        #expect(throws: PracticeFocus.Failure.needsSong) { try focus.choose(.changes(.fromSong)) }
        focus.choose(Self.song)
        try focus.choose(.changes(.fromSong))
        focus.clearSong()
        #expect(focus.drills.isEmpty)
        #expect(!focus.isChosen)
    }

    @Test func drillsKeepTheirOrderOneOfEachKind() throws {
        // Arrange
        var focus = PracticeFocus()
        let gToD = try #require(
            Chord(symbol: "G").flatMap { from in Chord(symbol: "D").map { (from, $0) } })

        // Act
        try focus.choose(.changes(.pair(ChordChange(from: gToD.0, to: gToD.1))))
        try focus.choose(.warmUp)
        try focus.choose(.scale(.nextOnPath))
        try focus.choose(.warmUp)

        // Assert
        #expect(focus.drills.map(\.slot) == [.warmUp, .scale, .changes])
    }

    // MARK: Draft

    @Test func editingAStepsMinutesChangesTheTotal() throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)
        var draft = PlanDraft(suggested: try SessionPlan.suggest(minutes: 20, focus: focus))
        let song = try #require(draft.steps.first { $0.kind == .song })

        // Act
        try draft.setMinutes(song.minutes + 3, of: song.id)

        // Assert
        #expect(draft.totalMinutes == 23)
        #expect(draft.isEdited)
        draft.reset()
        #expect(draft.totalMinutes == 20)
        #expect(!draft.isEdited)
    }

    @Test func stepsCanBeAddedMovedAndRemovedButNotTheLast() throws {
        // Arrange
        var focus = PracticeFocus()
        try focus.choose(.warmUp)
        var draft = PlanDraft(suggested: try SessionPlan.suggest(minutes: 5, focus: focus))

        // Act
        let scale = try draft.add(.drill(.scale(.nextOnPath)), minutes: 4)
        try draft.move(scale, by: -1)
        let warmUp = try #require(draft.steps.last)
        try draft.remove(warmUp.id)

        // Assert
        #expect(draft.steps.map(\.step) == [.drill(.scale(.nextOnPath))])
        #expect(throws: PlanDraft.EditError.lastStep) { try draft.remove(scale) }
        #expect(throws: PlanDraft.EditError.minutesOutOfRange) {
            try draft.setMinutes(0, of: scale)
        }
    }

    @Test func aPlanUnderFiveMinutesCantBeApproved() throws {
        // Arrange
        var focus = PracticeFocus()
        try focus.choose(.warmUp)
        var draft = PlanDraft(suggested: try SessionPlan.suggest(minutes: 5, focus: focus))
        let only = try #require(draft.steps.first)
        try draft.setMinutes(3, of: only.id)

        // Act & Assert
        #expect(throws: SessionPlan.Failure.tooShort(minimum: 5)) { try draft.approve() }
        try draft.setMinutes(5, of: only.id)
        #expect(try draft.approve().totalMinutes == 5)
    }
}
