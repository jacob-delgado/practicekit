import Practice
import PracticeVocabulary
import Testing

struct PracticeProgressTests {
    @Test func fiveCleanInARowPasses() {
        // Act & Assert
        #expect(PracticeProgress.passed([false, true, true, true, true, true]))
        #expect(!PracticeProgress.passed([true, true, true, true, false, true]))
    }

    @Test func fivePracticeDaysWithoutAPassIsStuck() {
        // Act & Assert
        #expect(PracticeProgress.isStuck(passedByDay: [true, false, false, false, false, false]))
        #expect(!PracticeProgress.isStuck(passedByDay: [false, false, false, false, true]))
    }

    @Test func fewerThanFiveDaysIsTooSoonToSay() {
        // Act & Assert
        #expect(!PracticeProgress.isStuck(passedByDay: [false, false, false, false]))
    }

    @Test func fiveDaysWithoutABetterTempoIsStuck() {
        // Act & Assert: 80 BPM, then five days no faster
        #expect(
            PracticeProgress.tempo(bestByDay: [80, 78, 80, nil, 79, 80]) == .notMoving(atBPM: 80))
    }

    @Test func aFasterDayWithinFiveIsMoving() {
        // Act & Assert: 85 on the second day, four days since
        #expect(PracticeProgress.tempo(bestByDay: [80, 85, 85, 84, 85, 85]) == .moving)
    }

    @Test func withoutATempoTheTempoRuleCantSay() {
        // Act & Assert: nil, so the pass rule decides instead
        #expect(PracticeProgress.tempo(bestByDay: [nil, nil, nil, nil, nil, nil]) == .unknown)
    }

    @Test(arguments: [
        // the song flat, its chorus faster two days ago: moving
        (
            [80, 80, 80, nil, 80, 80], [SectionID.chorus: [nil, nil, 60, 64, 68, nil]],
            PracticeProgress.TempoVerdict.moving
        ),
        // the song and its chorus both flat: not moving, at the song's
        // tempo
        (
            [80, 80, 80, 80, 80, 80], [SectionID.chorus: [60, 60, 60, 60, 60, 60]],
            .notMoving(atBPM: 80)
        ),
        // only the chorus played, flat: not moving, at the chorus's
        (
            [nil, nil, nil, nil, nil, nil], [SectionID.chorus: [60, 60, 60, 60, 60, 60]],
            .notMoving(atBPM: 60, section: .chorus)
        ),
        // the chorus and the verse flat: at the slower, the hardest part
        (
            [nil, nil, nil, nil, nil, nil],
            [SectionID.verse: [70, 70, 70, 70, 70, 70], .chorus: [60, 60, 60, 60, 60, 60]],
            .notMoving(atBPM: 60, section: .chorus)
        ),
        // no tempo at all: the pass rule decides
        ([nil, nil, nil, nil, nil, nil], [:], .unknown),
    ])
    func aSectionGettingFasterIsTheSongMoving(
        song: [Int?], sections: [SectionID: [Int?]], verdict: PracticeProgress.TempoVerdict
    ) {
        // Act & Assert: working a section on its own is the way back up
        #expect(PracticeProgress.tempo(wholeSongByDay: song, sectionsByDay: sections) == verdict)
    }

    private static let verse = PracticeItem.section(id: .verse)
    private static let scale = PracticeItem.scale(id: "A-minor-pentatonic-1")

    /// The verse's song, at 100 BPM, so a speed reads as its BPM.
    private static let songTempo = SongTempo(foundBPM: 100)

    private static func clean(_ bpm: Int) -> PracticeProgress.Rep {
        PracticeProgress.Rep(
            isClean: true, isColdRun: false, tempo: .song(speed: Double(bpm) / 100),
            songTempo: songTempo)
    }

    private static func miss(_ bpm: Int) -> PracticeProgress.Rep {
        PracticeProgress.Rep(
            isClean: false, isColdRun: false, tempo: .song(speed: Double(bpm) / 100),
            songTempo: songTempo)
    }

    private static func cleanToTheMetronome(_ bpm: Int) -> PracticeProgress.Rep {
        PracticeProgress.Rep(
            isClean: true, isColdRun: false, tempo: .metronome(bpm: bpm), songTempo: nil)
    }

    @Test func aTempoGoalIsMetByFiveCleanInARowAtItOnItsItem() {
        // Arrange: the verse, a cold run, four clean at 80, a miss, then
        // five clean at 80 or faster
        let cold = PracticeProgress.Rep(
            isClean: true, isColdRun: true, tempo: .song(speed: 0.8), songTempo: Self.songTempo)
        let reps =
            [cold] + Array(repeating: Self.clean(80), count: 4) + [Self.miss(80)]
            + [80, 82, 80, 85, 80].map(Self.clean)

        // Act
        let day = PracticeProgress.DayTotals(
            steps: [.init(item: Self.verse, reps: reps)], minutes: 20)

        // Assert: met at 80, not at 81
        #expect(day.isMet(.tempo(.speed(0.8), on: Self.verse), cleanToPass: 5))
        #expect(!day.isMet(.tempo(.speed(0.81), on: Self.verse), cleanToPass: 5))
    }

    /// A goal is met as the person reads it: five runs shown at 80 BPM
    /// meet a goal shown at 80 BPM, though their share is a little under
    /// the goal's.
    @Test func runsShownAtAGoalsBPMMeetIt() throws {
        // Arrange: a song at 120.3 BPM, a goal of 80 BPM kept as its share,
        // and five clean runs at a share under it that read as 80 BPM too
        let tempo = SongTempo(foundBPM: 120.3)
        let goal = try #require(tempo.speed(ofBPM: 80))
        let run = PracticeProgress.Rep(
            isClean: true, isColdRun: false, tempo: .song(speed: 0.665), songTempo: tempo)

        // Act
        let day = PracticeProgress.DayTotals(
            steps: [.init(item: Self.verse, reps: Array(repeating: run, count: 5))], minutes: 20)

        // Assert
        #expect(0.665 < goal)
        #expect(day.isMet(.tempo(.speed(goal), on: Self.verse), cleanToPass: 5))
    }

    @Test func aSlowerCleanRepBreaksTheRunAtATempo() {
        // Arrange: four clean at 80, one at 75, four more at 80
        let reps =
            Array(repeating: Self.clean(80), count: 4) + [Self.clean(75)]
            + Array(repeating: Self.clean(80), count: 4)

        // Act
        let day = PracticeProgress.DayTotals(
            steps: [.init(item: Self.verse, reps: reps)], minutes: 20)

        // Assert
        #expect(day.longestCleanRun(on: Self.verse, reaching: .speed(0.8)) == 4)
        #expect(day.longestCleanRun(on: Self.verse) == 9)
    }

    @Test func anotherItemsRepsDontCount() {
        // Arrange: five clean at 80 on the scale, none on the verse
        let reps = Array(repeating: Self.cleanToTheMetronome(80), count: 5)

        // Act
        let day = PracticeProgress.DayTotals(
            steps: [.init(item: Self.scale, reps: reps)], minutes: 20)

        // Assert
        #expect(day.isMet(.tempo(.bpm(80), on: Self.scale), cleanToPass: 5))
        #expect(!day.isMet(.tempo(.speed(0.8), on: Self.verse), cleanToPass: 5))
        #expect(!day.isMet(.streak(count: 5, on: Self.verse), cleanToPass: 5))
    }

    @Test func anItemsRunDoesntCarryFromOneStretchToTheNext() {
        // Arrange: the verse, three clean, the scale between, then two more
        // clean on the verse with its eyes closed
        let steps: [PracticeProgress.ItemReps] = [
            .init(item: Self.verse, reps: Array(repeating: Self.clean(80), count: 3)),
            .init(item: Self.scale, reps: [Self.cleanToTheMetronome(90)]),
            .init(item: Self.verse, reps: Array(repeating: Self.clean(80), count: 2)),
        ]

        // Act
        let day = PracticeProgress.DayTotals(steps: steps, minutes: 20)

        // Assert: back to back, as the coach and Progress count them
        #expect(day.longestCleanRun(on: Self.verse) == 3)
        #expect(!day.isMet(.streak(count: 5, on: Self.verse), cleanToPass: 5))
    }

    @Test func minutesCountAnyPractice() {
        // Arrange
        let reps = Array(repeating: Self.clean(80), count: 5)

        // Act
        let day = PracticeProgress.DayTotals(
            steps: [.init(item: Self.verse, reps: reps)], minutes: 22)

        // Assert
        #expect(day.isMet(.minutes(20), cleanToPass: 5))
        #expect(!day.isMet(.minutes(30), cleanToPass: 5))
    }
}
