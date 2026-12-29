import Journal
import Testing

/// The fingerprint `journal.version` names of the raw values the build
/// that kept the journal last knows, in the columns an open counts: a raw
/// value added moves it, so the first open after an update counts again,
/// and the order an enum lists its cases in leaves it.
struct KnownValuesFingerprintTests {
    /// The quiz's topics and ranks, which an open reads unnamed and
    /// doesn't count (`NewerValueTests`).
    private static let quizColumns: Set = [
        "QuizAnswer.rank", "QuizDayStanding.best", "QuizDayStanding.topicValue",
    ]

    @Test func theKnownValuesAreTheShapesStoredEnumsTheOpenCounts() async {
        // Arrange
        let listed = await Journal.shape.rawValues

        // Act
        let known = Journal.knownValues

        // Assert
        #expect(known == listed.filter { !Self.quizColumns.contains($0.key) })
        #expect(Journal.knownValuesFingerprint == Journal.knownValuesFingerprint(of: known))
    }

    @Test(arguments: Journal.knownValues.keys.sorted())
    func aRawValueAddedMovesIt(column: String) {
        // Arrange
        var known = Journal.knownValues
        let before = Journal.knownValuesFingerprint(of: known)

        // Act
        known[column, default: []].append("aValueOfANewerBuild")

        // Assert
        #expect(Journal.knownValuesFingerprint(of: known) != before)
    }

    @Test func theOrderOfAColumnsValuesLeavesIt() {
        // Arrange
        let known = Journal.knownValues

        // Act
        let reversed = known.mapValues { Array($0.reversed()) }

        // Assert
        #expect(reversed != known)
        #expect(Journal.knownValuesFingerprint(of: reversed) == Journal.knownValuesFingerprint)
    }

    @Test func aValueMovedToTheNextColumnMovesIt() throws {
        // Arrange: the same values in all, as an encoding of them alone sees
        let columns = Journal.knownValues.keys.sorted()
        try #require(columns.count > 1)
        var known = Journal.knownValues
        let moved = known[columns[0], default: []].popLast()
        known[columns[1], default: []].append(try #require(moved))

        // Act
        let fingerprint = Journal.knownValuesFingerprint(of: known)

        // Assert
        #expect(fingerprint != Journal.knownValuesFingerprint)
    }
}
