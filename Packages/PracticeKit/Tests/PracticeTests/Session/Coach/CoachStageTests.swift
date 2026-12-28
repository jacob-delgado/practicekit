import Foundation
import Practice
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// Where the coach of the step on now is, as its panel shows it, and what
/// Return and Delete do there.
struct CoachStageTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1_000)
    private static let song = SongFocus.whole(songA)
    private static let verse = SongFocus.Part(id: .verse, name: "Verse", seconds: 0...20)
    private static let bridge = SongFocus.Part(id: .bridge, name: "Bridge", seconds: 40...60)

    /// Each step's place in ``run()``.
    enum Step: Int, Sendable {
        case warmUp, scale, coldRun, song, review
    }

    /// A warm-up, a scale, the song's cold run alone, the song, and a
    /// review.
    private static func run() throws -> SessionRun {
        SessionRun(
            plan: try PlanDraft(suggested: [
                PlannedStep(.drill(.warmUp), minutes: 2),
                PlannedStep(.drill(.scale(.nextOnPath)), minutes: 3),
                PlannedStep(.coldRun(song), minutes: 2), PlannedStep(.song(song), minutes: 5),
                PlannedStep(.review, minutes: 5),
            ]).approve(),
            at: start)
    }

    /// `run` on `step`.
    private static func run(on step: Step) throws -> SessionRun {
        var run = try run()
        try run.go(to: step.rawValue, at: start)
        return run
    }

    /// The stage of `run`'s step, its scale counting runs in a row.
    private static func stage(_ run: SessionRun) -> CoachStage {
        CoachStage(of: run, scale: .runsInARow)
    }

    /// A review on its run through, missed over the whole song with the
    /// verse and the bridge marked.
    private static func reviewMissed() throws -> SessionRun {
        var run = try run(on: .review)
        try run.record(
            .miss,
            runningThrough: RunThrough.Played(.song(parts: [verse, bridge]), atFullSpeed: 92),
            countIn: .notUnderWay)
        return run
    }

    @Test func aWarmUpCountsItsRunsAndOffersHelp() throws {
        // Arrange
        let run = try Self.run(on: .warmUp)

        // Act
        let stage = Self.stage(run)

        // Assert
        #expect(stage == .counting)
        #expect(stage.keys == .markARun)
        #expect(stage.offersHelp)
    }

    @Test func aSongStepAsksForTheDaysColdRunThenCounts() throws {
        // Arrange
        var run = try Self.run(on: .song)
        let before = Self.stage(run)

        // Act
        try run.record(.miss, countIn: .notUnderWay)

        // Assert
        #expect(before == .firstRun(.cold))
        #expect(before.keys == .markARun && before.offersHelp)
        #expect(Self.stage(run) == .counting)
    }

    @Test func aSongStepAfterTheDaysColdRunAsksForAWarmFirstRun() throws {
        // Arrange
        var run = try Self.run(on: .song)

        // Act
        run.coldRunPlayedEarlier()

        // Assert
        #expect(Self.stage(run) == .firstRun(.warm))
    }

    @Test func aStepForTheColdRunAloneTakesNoMoreOnceItIsPlayed() throws {
        // Arrange
        var run = try Self.run(on: .coldRun)
        let before = Self.stage(run)

        // Act
        try run.record(.clean, countIn: .notUnderWay)

        // Assert
        let after = Self.stage(run)
        #expect(before == .firstRun(.cold))
        #expect(after == .done(.coldRunAlone))
        #expect(after.keys == .nothingLeft)
        #expect(!after.offersHelp)
    }

    @Test func aStepForTheColdRunAloneTakesNoneOncePlayedEarlier() throws {
        // Arrange
        var run = try Self.run(on: .coldRun)

        // Act
        run.coldRunPlayedEarlier()

        // Assert
        #expect(Self.stage(run) == .done(.coldRunAlone))
    }

    @Test func aScaleAwaitingARunFromMemoryJudgesItAlone() throws {
        // Arrange
        let run = try Self.run(on: .scale)

        // Act
        let stage = CoachStage(of: run, scale: .runFromMemory)

        // Assert
        #expect(stage == .scaleFromMemory)
        #expect(stage.keys == .markARun && stage.offersHelp)
        #expect(Self.stage(run) == .counting)
    }

    /// The review's relaxed minute and a recall's phrases are free play:
    /// no count, no dots, and Return takes no run, though help stays.
    @Test func aScalePlayedFreelyAfterItsRunFromMemoryTakesNoRuns() throws {
        // Arrange: runs counted on the step before its run from memory
        var run = try Self.run(on: .scale)
        try run.record(.clean, countIn: .notUnderWay)

        // Act
        let stage = CoachStage(of: run, scale: .freePlay)

        // Assert
        #expect(stage == .freePlay)
        #expect(stage.keys == .nothingLeft && stage.offersHelp)
        #expect(!stage.countsCleanInARow && stage.cleanMeans(of: run.step.step) == nil)
    }

    /// Played freely there's no run to fix, so Stuck's advice, which is
    /// for one, has nothing to help with; nor in a scale's run from
    /// memory, one run judged on its own, whose advice for a next try
    /// would give the shape away. A tense hand still has its help.
    @Test(arguments: [
        (CoachStage.freePlay, HelpReason.tense, true), (.freePlay, .stuck, false),
        (.scaleFromMemory, .tense, true), (.scaleFromMemory, .stuck, false),
        (.counting, .stuck, true), (.counting, .tense, true), (.done(.coldRunAlone), .tense, false),
    ])
    func helpIsOfferedForWhatThereIsToHelpWith(
        stage: CoachStage, reason: HelpReason, offered: Bool
    ) {
        // Act
        let offers = stage.offersHelp(for: reason)

        // Assert
        #expect(offers == offered)
    }

    @Test(
        arguments: [Step.warmUp, .song, .review], [CoachStage.ScaleAwaits.runFromMemory, .freePlay])
    func onlyTheScaleStepReadsWhatItsScaleAwaits(
        _ step: Step, scale: CoachStage.ScaleAwaits
    )
        throws
    {
        // Arrange
        let run = try Self.run(on: step)

        // Act
        let stage = CoachStage(of: run, scale: scale)

        // Assert: as though it counted runs in a row
        #expect(stage == Self.stage(run))
    }

    @Test func aReviewMissedIsAskedHowItWentThenLoopsTheSlipAndPlaysOnceMore() throws {
        // Arrange
        var run = try Self.run(on: .review)

        // Act: awaiting the run
        let awaiting = Self.stage(run)

        // Assert: awaiting the run
        #expect(awaiting == .runThrough(.run))
        #expect(awaiting.keys == .markARun && awaiting.offersHelp)

        // Act: missed
        run = try Self.reviewMissed()

        // Assert: asked whether it kept going, with no help under it
        let keptGoing = Self.stage(run)
        #expect(keptGoing == .runThrough(.ifItKeptGoing))
        #expect(keptGoing.keys == .answerKeptGoing && !keptGoing.offersHelp)

        // Act: it stopped
        try run.answerRunThrough(.stopped)

        // Assert: asked where, among the song's parts
        let whereSlipped = Self.stage(run)
        #expect(whereSlipped == .runThrough(.whereItSlipped(among: [Self.verse, Self.bridge])))
        #expect(whereSlipped.keys == .skipSayingWhere && !whereSlipped.offersHelp)

        // Act: in the bridge
        try run.runThroughSlipped(in: Self.bridge)

        // Assert: the bridge looped
        let looping = Self.stage(run)
        #expect(looping == .loopingTheSlip(slippedIn: Self.bridge, after: .runThrough))
        #expect(looping.keys == .markARun && looping.offersHelp)

        // Act: it holds
        for _ in 1...3 { try run.record(.clean, countIn: .notUnderWay) }

        // Assert: once more
        #expect(Self.stage(run) == .awaitingOnceMore(slippedIn: Self.bridge))

        // Act: once more, clean
        try run.record(.clean, countIn: .notUnderWay)

        // Assert: reviewed
        let done = Self.stage(run)
        #expect(done == .done(.reviewed(.cleanOnceMore)))
        #expect(done.keys == .nothingLeft && !done.offersHelp)
    }

    @Test func aMissedRunOnceMoreGoesBackToLoopingTheSlip() throws {
        // Arrange: stopped in the bridge, which held
        var run = try Self.reviewMissed()
        try run.answerRunThrough(.stopped)
        try run.runThroughSlipped(in: Self.bridge)
        for _ in 1...3 { try run.record(.clean, countIn: .notUnderWay) }

        // Act
        try run.record(.miss, countIn: .notUnderWay)

        // Assert: looped again, after the run once more
        #expect(Self.stage(run) == .loopingTheSlip(slippedIn: Self.bridge, after: .onceMoreMissed))
    }

    @Test func aCleanRunThroughIsAllTheReviewTakes() throws {
        // Arrange
        var run = try Self.run(on: .review)

        // Act
        try run.record(
            .clean, runningThrough: RunThrough.Played(.song(parts: []), atFullSpeed: 92),
            countIn: .notUnderWay)

        // Assert
        #expect(Self.stage(run) == .done(.reviewed(.cleanThrough)))
    }

    @Test func aMissOverASongWithNoPartsMarkedLoopsWithNoPlaceSaid() throws {
        // Arrange
        var run = try Self.run(on: .review)
        try run.record(
            .miss, runningThrough: RunThrough.Played(.song(parts: []), atFullSpeed: 92),
            countIn: .notUnderWay)

        // Act
        try run.answerRunThrough(.keptGoing)

        // Assert
        #expect(Self.stage(run) == .loopingTheSlip(slippedIn: nil, after: .runThrough))
    }

    @Test(arguments: [
        CoachStage.firstRun(.cold), .firstRun(.warm), .counting, .runThrough(.run),
        .awaitingOnceMore(slippedIn: nil),
    ])
    func aRunMarkedIsJudgedByItsStepsClean(_ stage: CoachStage) {
        // Act
        let said = stage.cleanMeans(of: .review)

        // Assert
        #expect(said == "Clean: nothing a listener would notice. Unsure? Call it a miss.")
    }

    @Test func aSlipLoopedIsJudgedAsAnyRunIs() {
        // Arrange
        let looping = CoachStage.loopingTheSlip(slippedIn: nil, after: .runThrough)

        // Act
        let said = looping.cleanMeans(of: .review)

        // Assert
        #expect(
            said == "Clean: right notes, each clear, no stray strings, in time, no stops. "
                + "Unsure? Call it a miss.")
    }

    @Test(arguments: [
        CoachStage.runThrough(.ifItKeptGoing), .runThrough(.whereItSlipped(among: [])),
        .done(.coldRunAlone), .done(.reviewed(.cleanThrough)), .scaleFromMemory, .freePlay,
    ])
    func noCleanIsSaidWhereNoRunIsMarked(_ stage: CoachStage) {
        // Act
        let said = stage.cleanMeans(of: .review)

        // Assert
        #expect(said == nil)
    }

    @Test(arguments: [
        CoachStage.firstRun(.warm), .counting,
        .loopingTheSlip(slippedIn: nil, after: .runThrough),
        .loopingTheSlip(slippedIn: nil, after: .onceMoreMissed),
    ])
    func aRunMarkedHereCountsTowardTheCleanInARow(_ stage: CoachStage) {
        // Act
        let counts = stage.countsCleanInARow

        // Assert
        #expect(counts)
    }

    @Test(arguments: [
        CoachStage.firstRun(.cold), .scaleFromMemory, .freePlay, .runThrough(.run),
        .runThrough(.ifItKeptGoing), .runThrough(.whereItSlipped(among: [])),
        .awaitingOnceMore(slippedIn: nil), .done(.coldRunAlone),
        .done(.reviewed(.cleanThrough)), .done(.reviewed(.cleanOnceMore)),
    ])
    func aRunMarkedHereIsNoneOfTheCleanInARow(_ stage: CoachStage) {
        // Act
        let counts = stage.countsCleanInARow

        // Assert
        #expect(!counts)
    }

    @Test(arguments: [
        (MarkKeys.markARun, "Clean", "Miss"), (.answerKeptGoing, "Kept Going", "Stopped"),
        (.skipSayingWhere, "Clean", "Skip"), (.nothingLeft, "Clean", "Miss"),
    ])
    func eachKeyIsNamedForWhatItDoes(keys: MarkKeys, clean: String, miss: String) {
        // Act
        let titles = (keys.title(of: .clean), keys.title(of: .miss))

        // Assert
        #expect(titles == (clean, miss))
    }

    @Test(arguments: [
        (MarkKeys.markARun, true, true, false), (.answerKeptGoing, true, true, true),
        (.skipSayingWhere, false, true, true), (.nothingLeft, false, false, false),
    ])
    func eachKeyDoesWhatItsStageTakes(
        keys: MarkKeys, takesClean: Bool, takesMiss: Bool, answersAQuestion: Bool
    ) {
        // Act
        let taken = (keys.takes(.clean), keys.takes(.miss), keys.answerAQuestion)

        // Assert
        #expect(taken == (takesClean, takesMiss, answersAQuestion))
    }
}
