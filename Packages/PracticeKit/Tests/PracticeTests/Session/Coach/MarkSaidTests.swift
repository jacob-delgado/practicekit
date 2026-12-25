import Practice
import PracticeVocabulary
import Testing

/// What VoiceOver hears as Clean or Miss is marked: the mark, by the run
/// it was, and the count where the run goes toward it, as the dots read
/// it, for someone who can't see the coach's line or its dots change.
struct MarkSaidTests {
    private static let bridge = SongFocus.Part(id: .bridge, name: "Bridge", seconds: 40...60)

    @Test(arguments: [
        (CoachStage.scaleFromMemory, Rep.clean, "From memory: clean."),
        (.firstRun(.cold), .miss, "Cold run: miss."),
        (.runThrough(.run), .miss, "Run through: miss."),
        (.awaitingOnceMore(slippedIn: bridge), .clean, "Once more: clean."),
    ])
    func aRunJudgedOnItsOwnIsSaidByWhatItWas(stage: CoachStage, rep: Rep, said: String) {
        // Act
        let words = stage.markSaid(rep, leaving: 0, of: 5)

        // Assert: no count, which the run isn't one of
        #expect(words == said)
    }

    @Test(arguments: [
        (CoachStage.counting, Rep.clean, 3, "Clean: 3 clean in a row, 2 to go."),
        (.counting, .miss, 0, "Miss: 5 clean in a row to go."),
        (.counting, .clean, 5, "Clean: 5 clean in a row."),
        (.firstRun(.warm), .clean, 1, "First run: clean. 1 clean in a row, 4 to go."),
        (
            .loopingTheSlip(slippedIn: bridge, after: .runThrough), .clean, 2,
            "Clean: 2 clean in a row, 3 to go."
        ),
    ])
    func aRunTowardTheCountSaysTheCountItLeaves(
        stage: CoachStage, rep: Rep, cleanInARow: Int, said: String
    ) {
        // Act
        let words = stage.markSaid(rep, leaving: cleanInARow, of: 5)

        // Assert
        #expect(words == said)
    }

    @Test(arguments: [
        CoachStage.runThrough(.ifItKeptGoing), .runThrough(.whereItSlipped(among: [bridge])),
        .done(.coldRunAlone), .done(.reviewed(.cleanThrough)), .freePlay,
    ])
    func noRunMarkedSaysNothing(stage: CoachStage) {
        // Act
        let words = stage.markSaid(.clean, leaving: 0, of: 5)

        // Assert
        #expect(words == nil)
    }
}
