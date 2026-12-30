import Practice
import PracticeVocabulary
import Testing

/// The song "Harbor Road" names in these tests.
private let harborRoad = SongID()
/// The song "Song A" names in these tests.
private let songA = SongID()

struct RepCoachTests {
    private static let chorus = PlayedStretch.section(id: .chorus, name: "Chorus", loop: 2...4)

    @Test func aSongItemStartsWithItsColdRun() {
        // Arrange
        var coach = RepCoach(startsWithColdRun: true)

        // Act
        coach.record(.miss)

        // Assert
        #expect(coach.coldRun == .miss)
        #expect(coach.streak == 0 && coach.reps.isEmpty)
        #expect(!coach.awaitsColdRun)
    }

    @Test func afterTheDaysColdRunTheFirstRunIsAskedForAloneAndCounted() {
        // Arrange: the song's cold run came earlier today
        var coach = RepCoach(startsWithColdRun: true)
        coach.coldRunPlayedEarlier()
        let asksForItsFirstRun = coach.awaitsFirstRun && !coach.awaitsColdRun

        // Act
        let first = coach.record(.clean)
        for _ in 1...4 { coach.record(.clean) }

        // Assert: no cold run of its own; the first is one of five clean
        #expect(asksForItsFirstRun)
        #expect(first?.wasColdRun == false)
        #expect(coach.coldRun == nil)
        #expect(coach.hasPassed)
    }

    @Test(arguments: [Rep.clean, .miss])
    func aFirstRunAfterTheDaysColdRunIsKeptForTheSummary(_ rep: Rep) {
        // Arrange
        var coach = RepCoach(startsWithColdRun: true)
        coach.coldRunPlayedEarlier()

        // Act
        coach.record(rep)
        coach.record(.clean)

        // Assert
        #expect(coach.firstRun == rep)
    }

    @Test func aCoachWithoutAColdRunHasNoFirstRun() {
        // Arrange: a warm-up's or scale's coach
        var coach = RepCoach(startsWithColdRun: false)

        // Act
        coach.record(.clean)

        // Assert
        #expect(coach.firstRun == nil)
    }

    @Test func theColdRunIsTheFirstRun() {
        // Arrange
        var coach = RepCoach(startsWithColdRun: true)

        // Act
        coach.record(.miss)
        coach.record(.clean)

        // Assert
        #expect(coach.firstRun == .miss)
    }

    @Test func aCoachPastItsColdRunIsUnchangedByAnEarlierOne() {
        // Arrange
        var coach = RepCoach(startsWithColdRun: true)
        coach.record(.miss)
        coach.record(.clean)

        // Act
        coach.coldRunPlayedEarlier()

        // Assert
        #expect(coach.coldRun == .miss)
        #expect(coach.streak == 1 && !coach.awaitsFirstRun)
    }

    @Test func fiveCleanInARowPasses() {
        // Arrange
        var coach = RepCoach(startsWithColdRun: false)

        // Act
        for _ in 1...5 { coach.record(.clean) }

        // Assert
        #expect(coach.hasPassed)
        #expect(coach.streak == 5)
    }

    @Test func aMissStartsTheCountAgain() {
        // Arrange
        var coach = RepCoach(startsWithColdRun: false)
        for _ in 1...4 { coach.record(.clean) }

        // Act
        coach.record(.miss)

        // Assert
        #expect(coach.streak == 0)
        #expect(coach.bestStreak == 4)
        #expect(!coach.hasPassed)
    }

    @Test func playingAnotherStretchStartsTheCountAgainWithoutAMiss() {
        // Arrange: three clean of the whole song
        var coach = RepCoach(startsWithColdRun: false)
        for _ in 1...3 { coach.record(.clean, over: .wholeSong) }

        // Act: two over the chorus
        for _ in 1...2 { coach.record(.clean, over: Self.chorus) }

        // Assert: two in a row, not five, and nothing missed
        #expect(coach.streak == 2)
        #expect(!coach.hasPassed)
        #expect(coach.reps == Array(repeating: .clean, count: 5))
    }

    @Test func theCountShowsNoneWhileTheSongPlaysAnotherStretch() {
        // Arrange: three clean of the whole song
        var coach = RepCoach(startsWithColdRun: false)
        for _ in 1...3 { coach.record(.clean, over: .wholeSong) }

        // Act
        let overTheChorus = coach.streak(over: Self.chorus)
        let overTheSong = coach.streak(over: .wholeSong)

        // Assert: none for the chorus, whose first run starts it again
        #expect(overTheChorus == 0)
        #expect(overTheSong == 3)
    }

    @Test func aLoopMovedToAnotherPassageStartsTheCountAgain() {
        // Arrange: three clean looping bars 3–4 at 120 BPM
        var coach = RepCoach(startsWithColdRun: false)
        for _ in 1...3 { coach.record(.clean, over: PlayedStretchTests.loop(4...8)) }

        // Act: two looping bars 10–11
        for _ in 1...2 { coach.record(.clean, over: PlayedStretchTests.loop(18...22)) }

        // Assert
        #expect(coach.streak == 2)
        #expect(!coach.hasPassed)
    }

    @Test func aLoopSavedAsASectionCarriesItsRunsOver() {
        // Arrange: two clean of the whole song, then four looping bars 3–4
        var coach = RepCoach(startsWithColdRun: false)
        for _ in 1...2 { coach.record(.clean, over: .wholeSong) }
        for _ in 1...4 { coach.record(.clean, over: PlayedStretchTests.loop(4...8)) }

        // Act: the loop saved as Riff, then one more clean
        let riff = PlayedStretch.section(id: .riff, name: "Riff", loop: 4...8)
        let carried = coach.carryRuns(from: PlayedStretchTests.loop(4...8), to: riff)
        let shown = coach.streak(over: riff)
        coach.record(.clean, over: riff)

        // Assert: the loop's four, not the song's, go on as Riff's
        #expect(carried == 4)
        #expect(shown == 4)
        #expect(coach.streak == 5 && coach.hasPassed)
    }

    @Test func aLoopNudgedThenSavedCarriesItsRunsOver() {
        // Arrange: three clean looping bars 3–4, then its end a beat later
        var coach = RepCoach(startsWithColdRun: false)
        for _ in 1...3 { coach.record(.clean, over: PlayedStretchTests.loop(4...8)) }

        // Act
        let carried = coach.carryRuns(
            from: PlayedStretchTests.loop(4...8.5),
            to: .section(id: .riff, name: "Riff", loop: 4...8.5))

        // Assert
        #expect(carried == 3)
    }

    @Test(arguments: [
        // Moved to another passage, then saved
        (
            PlayedStretchTests.loop(18...22),
            PlayedStretch.section(id: .riff, name: "Riff", loop: 18...22)
        ),
        // Moved onto a section: another loop, not this one saved
        (PlayedStretchTests.loop(4...8), .section(id: .chorus, name: "Chorus", loop: 4...8.5)),
        // A section looped again
        (
            .section(id: .verse, name: "Verse", loop: 4...8),
            .section(id: .riff, name: "Riff", loop: 4...8)
        ),
    ])
    func onlyTheLoopTheRunsWereOverSavedCarriesThem(earlier: PlayedStretch, now: PlayedStretch) {
        // Arrange: three clean looping bars 3–4
        var coach = RepCoach(startsWithColdRun: false)
        for _ in 1...3 { coach.record(.clean, over: PlayedStretchTests.loop(4...8)) }

        // Act
        let carried = coach.carryRuns(from: earlier, to: now)

        // Assert: none carried, and the count starts again with the next run
        #expect(carried == 0)
        #expect(coach.streak(over: now) == 0)
    }

    @Test func aSectionRenamedBetweenRunsIsTheSameStretch() {
        // Arrange: three clean over the chorus
        var coach = RepCoach(startsWithColdRun: false)
        for _ in 1...3 { coach.record(.clean, over: Self.chorus) }

        // Act: two more, the chorus renamed Hook
        let hook = PlayedStretch.section(id: .chorus, name: "Hook", loop: 2...4)
        for _ in 1...2 { coach.record(.clean, over: hook) }

        // Assert
        #expect(coach.streak == 5)
    }

    @Test func threeMissesInARowBringHelpUntilItIsTaken() {
        // Arrange
        var coach = RepCoach(startsWithColdRun: false)
        for _ in 1...3 { coach.record(.miss) }
        let offered = coach.needsHelp

        // Act
        coach.dismissHelp()

        // Assert
        #expect(offered)
        #expect(!coach.needsHelp)
    }

    @Test func theColdRunAndALaterSittingsFirstRunAreEachTheFirstRun() {
        // Arrange: one coach awaiting the cold run, one a later first run
        var cold = RepCoach(startsWithColdRun: true)
        var later = RepCoach(startsWithColdRun: true)
        later.coldRunPlayedEarlier()

        // Act
        let coldRun = cold.record(.miss)
        let firstRun = later.record(.clean)
        let rep = later.record(.clean)

        // Assert
        #expect([coldRun?.run, firstRun?.run, rep?.run] == [.coldRun, .firstRun, .rep])
    }

    @Test func aColdRunAloneTakesTheColdRunAndNoRunAfter() {
        // Arrange: a step for the song's cold run alone
        var coach = RepCoach(for: .coldRun(.whole(songA)))
        let awaitsIt = coach.awaitsColdRun

        // Act
        let coldRun = coach.record(.clean)
        let after = coach.record(.clean)

        // Assert: the cold run kept, and nothing counted after it
        #expect(awaitsIt)
        #expect(coldRun?.wasColdRun == true)
        #expect(after == nil)
        #expect(coach.isDone)
        #expect(coach.coldRun == .clean && coach.reps.isEmpty)
    }

    @Test func aColdRunAloneAfterTheDaysColdRunTakesNothing() {
        // Arrange
        var coach = RepCoach(for: .coldRun(.whole(songA)))

        // Act: the day's cold run came earlier
        coach.coldRunPlayedEarlier()
        let run = coach.record(.clean)

        // Assert: no warm first run asked for in its place
        #expect(coach.isDone && !coach.awaitsFirstRun)
        #expect(run == nil)
        #expect(coach.coldRun == nil && coach.firstRun == nil)
    }

    @Test func aSongStepsCoachIsNeverDone() {
        // Arrange
        var coach = RepCoach(for: .song(.whole(songA)))

        // Act
        coach.record(.clean)
        for _ in 1...5 { coach.record(.clean) }

        // Assert: it counts on past its cold run and its pass
        #expect(!coach.isDone)
        #expect(coach.reps.count == 5)
    }

    private static let wholeHarborRoad = SongFocus.whole(harborRoad)
    private static let chorusPart = SongFocus.part(
        harborRoad, .init(id: .chorus, name: "Chorus", seconds: 2...4))

    @Test func fiveCleanOnALoopDontPassASongStepButSayWhatComesNext() {
        // Arrange: a song step past its cold run
        var coach = RepCoach(for: .song(Self.wholeHarborRoad))
        coach.record(.miss)

        // Act
        for _ in 1...5 { coach.record(.clean, over: PlayedStretchTests.loop(10...14)) }

        // Assert: the dots fill; the step passes only on the whole song
        #expect(coach.streak == 5)
        #expect(!coach.hasPassed)
        #expect(
            coach.heldPassageLine(atBPM: 72, among: SongSections())
                == "5 clean in a row on the loop at 72 BPM. Widen it a bar each side, then play the whole song at 72."
        )
    }

    @Test func fiveCleanOnASectionDontPassASongStepButSayWhatComesNext() {
        // Arrange
        var coach = RepCoach(for: .song(Self.wholeHarborRoad))
        coach.record(.miss)

        // Act
        for _ in 1...5 { coach.record(.clean, over: Self.chorus) }

        // Assert
        #expect(!coach.hasPassed)
        #expect(
            coach.heldPassageLine(atBPM: 72, among: SongSections())
                == "5 clean in a row on Chorus alone at 72 BPM. Now play it from the bar before it into the bar after, then the whole song at 72."
        )
    }

    private static let riffInTheChorus = PlayedStretch.section(
        id: .riff, name: "Riff", loop: 2.5...3.5)
    /// The song's sections: the chorus, and the riff marked inside it.
    private static let chorusAndItsRiff = SongSections([
        SongSection(id: .chorus, name: "Chorus", start: 2, end: 4),
        SongSection(id: .riff, name: "Riff", start: 2.5, end: 3.5),
    ])

    @Test func fiveCleanOnAPartInsideAnotherSayToPlayTheOneAroundItNext() {
        // Arrange
        var coach = RepCoach(for: .song(Self.wholeHarborRoad))
        coach.record(.miss)

        // Act
        for _ in 1...5 { coach.record(.clean, over: Self.riffInTheChorus) }

        // Assert: out a step at a time, the chorus before the song
        #expect(
            coach.heldPassageLine(atBPM: 72, among: Self.chorusAndItsRiff)
                == "5 clean in a row on Riff alone at 72 BPM. Now play it from the bar before it into the bar after, then all of Chorus, then the whole song at 72."
        )
    }

    @Test func inThePartsOwnStepThePartAroundIsNamedOnce() {
        // Arrange: the chorus's step, and five clean on the riff in it
        var coach = RepCoach(for: .song(Self.chorusPart))
        coach.record(.miss)

        // Act
        for _ in 1...5 { coach.record(.clean, over: Self.riffInTheChorus) }

        // Assert
        #expect(
            coach.heldPassageLine(atBPM: 72, among: Self.chorusAndItsRiff)
                == "5 clean in a row on Riff alone at 72 BPM. Now play it from the bar before it into the bar after, then Chorus at 72."
        )
    }

    @Test(arguments: [chorus, .wholeSong])
    func aPartStepPassesOnItsPartOrTheWholeSong(_ played: PlayedStretch) {
        // Arrange
        var coach = RepCoach(for: .song(Self.chorusPart))
        coach.record(.miss)

        // Act
        for _ in 1...5 { coach.record(.clean, over: played) }

        // Assert
        #expect(coach.hasPassed)
        #expect(coach.heldPassageLine(atBPM: 72, among: SongSections()) == nil)
    }

    @Test func fiveCleanOnALoopInAPartStepSayToPlayThePart() {
        // Arrange
        var coach = RepCoach(for: .song(Self.chorusPart))
        coach.record(.miss)

        // Act
        for _ in 1...5 { coach.record(.clean, over: PlayedStretchTests.loop(2...3)) }

        // Assert
        #expect(!coach.hasPassed)
        #expect(
            coach.heldPassageLine(atBPM: nil, among: SongSections())
                == "5 clean in a row on the loop. Widen it a bar each side, then play Chorus."
        )
    }

    @Test func aStepPassesOnItsOwnStretchAfterFiveOnALoop() {
        // Arrange: five clean on a loop, then the loop cleared
        var coach = RepCoach(for: .song(Self.wholeHarborRoad))
        coach.record(.miss)
        for _ in 1...5 { coach.record(.clean, over: PlayedStretchTests.loop(10...14)) }

        // Act
        for _ in 1...5 { coach.record(.clean, over: .wholeSong) }

        // Assert
        #expect(coach.hasPassed)
        #expect(coach.heldPassageLine(atBPM: 72, among: SongSections()) == nil)
    }
}

struct PlayedStretchTests {
    /// A loop over `seconds` of a song at 120 BPM in 4/4, its leeway a bar.
    static func loop(_ seconds: ClosedRange<Double>) -> PlayedStretch {
        .loop(LoopedPassage(seconds: seconds, leeway: 2))
    }

    @Test(arguments: [3.5...8.0, 4.0...8.5, 4.5...8.5, 4.0...7.5, 4.0...8.0])
    func aLoopNudgedByABeatIsTheSamePassage(seconds: ClosedRange<Double>) {
        // Act & Assert: bars 3–4, an edge or both a beat either way
        #expect(Self.loop(seconds).continues(Self.loop(4...8)))
    }

    @Test(arguments: [6.0...10.0, 18.0...22.0, 4.0...10.0, 2.0...8.0])
    func aLoopMovedABarOrMoreIsAnotherPassage(seconds: ClosedRange<Double>) {
        // Act & Assert: bars 3–4, moved along, or made a bar longer
        #expect(!Self.loop(seconds).continues(Self.loop(4...8)))
    }
}

struct ChartedRunsTests {
    @Test(arguments: [StepKind.song, .eyesClosed])
    func aStepOnTheSessionsSongHasItsRunsCharted(kind: StepKind) {
        // Act & Assert
        #expect(kind.chartsRuns)
    }

    @Test(arguments: [StepKind.review, .hearIt, .warmUp, .scale, .chordChanges, .tune, .rest])
    func anyOtherStepHasNone(kind: StepKind) {
        // Act & Assert: a review plays something learned before
        #expect(!kind.chartsRuns)
    }
}

struct RepTempoTests {
    @Test(arguments: [StepKind.song, .hearIt, .eyesClosed, .review])
    func aStepThatPlaysTheSongTakesTheSongsTempo(kind: StepKind) {
        // Act & Assert
        #expect(kind.repTempo(songBPM: 120, clickBPM: 80) == 120)
    }

    @Test(arguments: [StepKind.scale, .warmUp, .chordChanges])
    func anyOtherStepTakesTheClicksTempo(kind: StepKind) {
        // Act & Assert: the click's, or none with the click off
        #expect(kind.repTempo(songBPM: 120, clickBPM: 80) == 80)
        #expect(kind.repTempo(songBPM: 120, clickBPM: nil) == nil)
    }

    @Test(arguments: [
        (Rep.clean, Optional(72), Optional(92), "clean at 72 of 92 BPM"),
        (.miss, 72, 92, "not clean, at 72 of 92 BPM"),
        (.clean, 92, 92, "clean at full speed (92 BPM)"),
        (.miss, 92, 92, "not clean, at full speed (92 BPM)"),
        (.clean, 96, 92, "clean at 96 BPM, past full speed (92)"),
        (.clean, 72, nil, "clean at 72 BPM"), (.miss, 72, nil, "not clean, at 72 BPM"),
        (.clean, nil, 92, "clean"), (.miss, nil, nil, "not clean"),
    ])
    func aRunIsSaidWithItsTempoAgainstFullSpeed(rep: Rep, bpm: Int?, full: Int?, said: String) {
        // Act & Assert
        #expect(rep.said(atBPM: bpm, fullSpeedBPM: full, certainty: .known) == said)
    }

    @Test(arguments: [
        (Rep.clean, Optional(72), Optional(92), "clean at about 72 of 92 BPM"),
        (.miss, 92, 92, "not clean, at full speed (about 92 BPM)"),
        (.clean, 72, nil, "clean at about 72 BPM"), (.miss, nil, 92, "not clean"),
    ])
    func aRunOfASongWhoseTempoIsEstimatedSaysAbout(
        rep: Rep, bpm: Int?, full: Int?, said: String
    ) {
        // Act & Assert: as the Speed row says it, an estimate being off by
        // as much as half or double
        #expect(rep.said(atBPM: bpm, fullSpeedBPM: full, certainty: .estimated) == said)
    }

    @Test(arguments: [
        (72, Optional(92), TempoCertainty.known, "72 of 92 BPM"),
        (92, 92, .known, "full speed (92 BPM)"),
        (96, 92, .known, "96 BPM, past full speed (92)"), (72, nil, .known, "72 BPM"),
        (72, 92, .estimated, "about 72 of 92 BPM"),
        (92, 92, .estimated, "full speed (about 92 BPM)"),
        (96, 92, .estimated, "about 96 BPM, past full speed (92)"),
        (72, nil, .estimated, "about 72 BPM"),
    ])
    func aTempoIsSaidAgainstFullSpeed(
        bpm: Int, full: Int?, certainty: TempoCertainty, said: String
    ) {
        // Act & Assert
        #expect(Rep.tempo(bpm, fullSpeedBPM: full, certainty: certainty) == said)
    }

    @Test(arguments: [
        (TempoCertainty.known, "120 BPM"), (.estimated, "about 120 BPM"),
    ])
    func aSongsTempoAloneSaysAboutWhileEstimated(certainty: TempoCertainty, said: String) {
        // Act & Assert
        #expect(certainty.said(120) == said)
    }
}
