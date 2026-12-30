import Testing

/// The timings' verdict on the rows over the bar: a row over it that isn't
/// known fails, as does one known that grew, or came well under it.
struct TimingVerdictTests {
    private let verdict = TimingVerdict(known: ["Progress, All": 400])

    @Test func aRowUnderTheBarPasses() {
        // Act
        let problems = verdict.problems(in: [("Today's refresh", 24)])

        // Assert
        #expect(problems.isEmpty)
    }

    @Test func aRowOverTheBarThatIsNotKnownFails() {
        // Act
        let problems = verdict.problems(in: [("The quiz's open", 80)])

        // Assert
        #expect(problems == [.newlyOver(screen: "The quiz's open", milliseconds: 80)])
    }

    @Test(arguments: [400.0, 300, 500])
    func aKnownRowWithinItsAllowanceOrFasterPasses(milliseconds: Double) {
        // Act
        let problems = verdict.problems(in: [("Progress, All", milliseconds)])

        // Assert
        #expect(problems.isEmpty)
    }

    @Test func aKnownRowThatGrewPastItsAllowanceFails() {
        // Act
        let problems = verdict.problems(in: [("Progress, All", 501)])

        // Assert
        #expect(problems == [.grew(screen: "Progress, All", milliseconds: 501, known: 400)])
    }

    @Test func aKnownRowNowWellUnderTheBarIsToComeOffTheList() {
        // Act
        let problems = verdict.problems(in: [("Progress, All", 39)])

        // Assert
        #expect(problems == [.nowUnder(screen: "Progress, All", milliseconds: 39)])
    }

    @Test(arguments: [40.0, 49])
    func aKnownRowJustUnderTheBarIsLeftAlone(milliseconds: Double) {
        // Act: within the allowance of the bar, as a run on a busy Mac
        // moves it either way
        let problems = verdict.problems(in: [("Progress, All", milliseconds)])

        // Assert
        #expect(problems.isEmpty)
    }

    @Test func aKnownRowNotTimedIsLeftAlone() {
        // Arrange: two rows known
        let twoKnown = TimingVerdict(known: ["Progress, All": 400, "The quiz planner": 52])

        // Act: a run narrowed to one of them
        let problems = twoKnown.problems(in: [("Progress, All", 400)])

        // Assert: the other, not timed, isn't taken as under the bar
        #expect(problems.isEmpty)
    }

    /// A wall clock on a Mac doing other work measures the work as much
    /// as the read: the loop row took 33 ms at a load of 10, 109 at 71.
    @Test(arguments: [
        (load: 4.0, cores: 10, judged: true), (5, 10, true), (5.1, 10, false), (71, 10, false),
    ])
    func onlyARunBegunOnAQuietMacIsJudged(load: Double, cores: Int, judged: Bool) {
        // Act & Assert
        #expect(TimingVerdict.judges(loadAtStart: load, cores: cores) == judged)
    }

    @Test func eachProblemSaysWhatToDo() {
        // Arrange
        let problems: [TimingVerdict.Problem] = [
            .newlyOver(screen: "A", milliseconds: 80),
            .grew(screen: "B", milliseconds: 501, known: 400),
            .nowUnder(screen: "C", milliseconds: 39),
        ]

        // Act
        let said = problems.map(\.said)

        // Assert
        #expect(
            said == [
                "A waits 80.0 ms, over the bar of 50 ms: bring it under, or list it in "
                    + "TimingVerdict.known with why.",
                "B waits 501.0 ms, past its known 400.0 ms and the 25% allowed: find what "
                    + "grew.",
                "C waits 39.0 ms, well under the bar (under 40 ms): take it off "
                    + "TimingVerdict.known.",
            ])
    }
}
