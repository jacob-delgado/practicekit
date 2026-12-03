import Audio
import Library
import Testing

struct TransposeRulesTests {
    private let text = """
        # semitones | part of the file name
        +1 | Warning
        -2 | good riddance   # capo 2

        +0.5 | Tuned Slightly
        """

    @Test func theFirstRuleWhoseNameAppearsInThePathWins() {
        // Arrange
        let rules = TransposeRules(parsing: text)

        // Act
        let shift = rules.semitones(for: "sub/19 Warning.m4a", default: Semitones(0))

        // Assert
        #expect(shift == Semitones(1))
    }

    @Test(arguments: [
        ("15 Good Riddance (Time of Your Life).m4a", -2.0),
        ("a/Tuned Slightly.m4a", 0.5),
        ("Unlisted Song.m4a", 3.0),
    ])
    func matchingIgnoresCaseAndFallsBackToTheDefault(path: String, expected: Double) {
        // Arrange
        let rules = TransposeRules(parsing: text)

        // Act
        let shift = rules.semitones(for: path, default: Semitones(3))

        // Assert
        #expect(shift == Semitones(expected))
    }

    @Test func malformedLinesAreReportedWithTheirLineNumber() {
        // Arrange
        let broken = "+1 | Warning\nnot a rule\nloud | Song\n"

        // Act
        let rules = TransposeRules(parsing: broken)

        // Assert
        #expect(
            rules.problems == [
                "line 2: expected \"+1 | song name\", got \"not a rule\"",
                "line 3: expected \"+1 | song name\", got \"loud | Song\"",
            ])
        #expect(rules.semitones(for: "Warning", default: Semitones(0)) == Semitones(1))
    }

    @Test func aMissingFileMeansNoRules() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }

        // Act
        let rules = try TransposeRules.load(from: folder.url.appending(path: "transpose.txt"))

        // Assert
        #expect(rules.semitones(for: "Anything", default: Semitones(0)) == Semitones(0))
    }

    @Test func rulesLoadFromAFile() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = try folder.write("-1 | Song\n", at: "transpose.txt")

        // Act
        let rules = try TransposeRules.load(from: file)

        // Assert
        #expect(rules.semitones(for: "My Song", default: Semitones(0)) == Semitones(-1))
    }
}
