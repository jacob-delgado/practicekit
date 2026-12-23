import Foundation
import Practice
import PracticeVocabulary
import Testing
import Theory

/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()

struct SessionPlanTests {
    private static let song = SongFocus.whole(songA)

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
    func everyPlanAddsUpGivesEachStepButTuneAMinuteAndKeepsWhatWasChosen(minutes: Int) throws {
        for focus in try Self.focuses() {
            // Act
            let plan = try SessionPlan.suggest(minutes: minutes, focus: focus)

            // Assert
            #expect(plan.reduce(0) { $0 + $1.minutes } == minutes)
            #expect(plan.allSatisfy { $0.minutes >= ($0.step == .tune ? 0 : 1) })
            #expect(plan.allSatisfy { $0.step != .tune || $0.minutes == 0 })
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
        #expect(plan.map(\.minutes) == [0, 4, 6])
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

    @Test(arguments: [10, 25, 60])
    func aGuitarTunedAtLaunchIsntTunedAgain(minutes: Int) throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)
        try focus.choose(.scale(.nextOnPath))

        // Act
        let plan = try SessionPlan.suggest(
            minutes: minutes, focus: focus, tuning: .tunedWithinTheHour)

        // Assert: no tuning, its minutes given to the rest
        #expect(!plan.contains { $0.step == .tune })
        #expect(plan.first?.step == .hearIt(Self.song))
        #expect(plan.map(\.minutes).reduce(0, +) == minutes)
    }

    @Test func tuningAtLaunchCountsForAnHour() {
        // Arrange: tuned at launch
        let tunedAt = Date(timeIntervalSinceReferenceDate: 0)
        let withinTheHour = tunedAt.addingTimeInterval(59 * 60)
        let pastTheHour = tunedAt.addingTimeInterval(61 * 60)

        // Act
        let soon = SessionPlan.Tuning(launchTunedAt: tunedAt, now: withinTheHour)
        let later = SessionPlan.Tuning(launchTunedAt: tunedAt, now: pastTheHour)
        let never = SessionPlan.Tuning(launchTunedAt: nil, now: withinTheHour)

        // Assert: strings drift, so a plan made over an hour later tunes
        #expect(soon == .tunedWithinTheHour)
        #expect(later == .due)
        #expect(never == .due)
    }

    @Test func tuningIsDueAgainOnceItsHourIsUp() {
        // Arrange: tuned at launch
        let tunedAt = Date(timeIntervalSinceReferenceDate: 0)

        // Act
        let lapses = SessionPlan.Tuning.lapses(afterTuningAt: tunedAt)

        // Assert: tuned up to that moment, due a moment after it
        #expect(SessionPlan.Tuning(launchTunedAt: tunedAt, now: lapses) == .tunedWithinTheHour)
        #expect(SessionPlan.Tuning(launchTunedAt: tunedAt, now: lapses + 1) == .due)
    }

    // MARK: Focus

    @Test func choosingAnotherSongDropsTheOldPart() {
        // Arrange
        var focus = PracticeFocus()
        let chorus = SongFocus.Part(id: .chorus, name: "Chorus", seconds: 30...60)
        focus.choose(.part(songA, chorus))

        // Act
        focus.choose(.whole(songB))

        // Assert
        #expect(focus.song == .whole(songB))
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

/// The song's own chord changes, drilled before it, would warm up its cold
/// run: with the cold run due, the plan splits the song's step around them.
struct ColdRunPlanTests {
    private static let song = SongFocus.whole(songA)

    /// Song A with the warm-up, the path's scale and `changes`.
    private static func everything(changes: Drill.ChangeChoice) throws -> PracticeFocus {
        var focus = PracticeFocus()
        focus.choose(song)
        try focus.choose(.warmUp)
        try focus.choose(.scale(.nextOnPath))
        try focus.choose(.changes(changes))
        return focus
    }

    /// G to D, two chords chosen rather than the song's own.
    private static func gToD() throws -> ChordChange {
        ChordChange(from: try #require(Chord(symbol: "G")), to: try #require(Chord(symbol: "D")))
    }

    @Test func theSongsColdRunComesBeforeItsOwnChangesAndItsRepsAfter() throws {
        // Arrange
        let focus = try Self.everything(changes: .fromSong)

        // Act
        let plan = try SessionPlan.suggest(minutes: 25, focus: focus)

        // Assert: the cold run, what stuck since last time, before the
        // drill warms its changes up; the reps play them just drilled
        #expect(
            plan.map(\.step) == [
                .tune, .hearIt(Self.song), .drill(.warmUp), .drill(.scale(.nextOnPath)),
                .coldRun(Self.song), .drill(.changes(.fromSong)), .song(Self.song), .review,
                .eyesClosed(Self.song),
            ])
    }

    @Test func twoChordsChosenComeBeforeTheSongWhole() throws {
        // Arrange: G to D, which isn't the song's own material
        let change = try Self.gToD()
        let focus = try Self.everything(changes: .pair(change))

        // Act
        let plan = try SessionPlan.suggest(minutes: 25, focus: focus)

        // Assert: one song step, its cold run first
        #expect(
            plan.map(\.step) == [
                .tune, .hearIt(Self.song), .drill(.warmUp), .drill(.scale(.nextOnPath)),
                .drill(.changes(.pair(change))), .song(Self.song), .review,
                .eyesClosed(Self.song),
            ])
    }

    @Test func aLaterSittingsSongHasNoColdRunToKeepApart() throws {
        // Arrange
        let focus = try Self.everything(changes: .fromSong)

        // Act: the day's cold run played in an earlier sitting
        let plan = try SessionPlan.suggest(minutes: 25, focus: focus, songToday: .playedEarlier)

        // Assert: the song in one step, its changes drilled just before it
        #expect(
            plan.map(\.step) == [
                .tune, .drill(.warmUp), .drill(.scale(.nextOnPath)), .drill(.changes(.fromSong)),
                .song(Self.song), .review, .eyesClosed(Self.song),
            ])
    }

    @Test(arguments: Array(8...30))
    func theColdRunTakesAThirdOfTheSongsMinutes(minutes: Int) throws {
        // Arrange: the song's own changes, and two chords chosen instead
        let own = try Self.everything(changes: .fromSong)
        let pair = try Self.everything(changes: .pair(Self.gToD()))

        // Act
        let split = try SessionPlan.suggest(minutes: minutes, focus: own)
        let whole = try SessionPlan.suggest(minutes: minutes, focus: pair)

        // Assert: the song's minutes shared, a third or so to the cold run
        // and never more than to the reps; every other step's as it was
        let song = try #require(whole.first { $0.step == .song(Self.song) }).minutes
        let coldRun = try #require(split.first { $0.step == .coldRun(Self.song) }).minutes
        let reps = try #require(split.first { $0.step == .song(Self.song) }).minutes
        #expect(coldRun + reps == song)
        #expect(coldRun >= 1 && reps >= coldRun)
        #expect(abs(Double(coldRun) - Double(song) / 3) <= 0.5)
        let rest = { (plan: [PlannedStep]) in plan.filter { $0.kind != .song }.map(\.minutes) }
        #expect(rest(split) == rest(whole))
    }

    @Test func fiveMinutesOnASongAndItsChangesSplitsTheSongAroundThem() throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)
        try focus.choose(.changes(.fromSong))

        // Act
        let plan = try SessionPlan.suggest(minutes: 5, focus: focus)

        // Assert
        #expect(
            plan.map(\.step) == [
                .coldRun(Self.song), .drill(.changes(.fromSong)), .song(Self.song),
            ])
        #expect(plan.map(\.minutes) == [1, 2, 2])
    }

    @Test(arguments: [5, 6, 7])
    func aPlanTooShortForEveryStepStillKeepsTheColdRunApart(minutes: Int) throws {
        // Arrange
        let focus = try Self.everything(changes: .fromSong)

        // Act
        let steps = try SessionPlan.suggest(minutes: minutes, focus: focus).map(\.step)

        // Assert: the method's own steps give way first
        let coldRun = try #require(steps.firstIndex(of: .coldRun(Self.song)))
        let changes = try #require(steps.firstIndex(of: .drill(.changes(.fromSong))))
        let reps = try #require(steps.firstIndex(of: .song(Self.song)))
        #expect(coldRun < changes && changes < reps)
    }
}
