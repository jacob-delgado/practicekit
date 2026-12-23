import Testing
import Theory

struct TheoryLessonTests {
    @Test func theKeysChapterComesFirstWithEightLessons() {
        // Act
        let keys = TheoryLesson.keys

        // Assert
        #expect(keys.map(\.chapter) == Array(repeating: .keys, count: 8))
        #expect(keys[5].title == "Every major key has a relative minor")
        #expect(keys.first?.title == "Notes and half steps")
        #expect(keys.last?.title == "Find any key on the neck")
    }

    /// The sharps' lesson leans on "the new key's 7th note", so the steps
    /// that number a scale's notes come first, with the scale to play.
    @Test func theMajorScalesStepsComeBeforeTheSharpsLeanOnItsSeventh() throws {
        // Arrange
        let keys = TheoryLesson.keys

        // Act
        let steps = try #require(keys.firstIndex { $0.text.contains("W-W-H-W-W-W-H") })
        let sharps = try #require(keys.firstIndex { $0.id == "keys.sharps" })

        // Assert: before, numbered, and G major up the low E string to hear
        #expect(steps < sharps)
        #expect(keys[steps].text.contains("G is 1, A 2, B 3, C 4, D 5, E 6, F♯ 7"))
        #expect(keys[steps].hear?.sound == .melody([43, 45, 47, 48, 50, 52, 54, 55]))
    }

    @Test func noLessonNumbersAChordBeforeTheLessonThatTeachesTheNumerals() throws {
        // Arrange
        let numerals: Set = ["ii", "iii", "iv", "vi", "vii", "II", "III", "IV", "VI", "VII"]
        let chords = try #require(TheoryLesson.keys.firstIndex { $0.id == "keys.chords" })

        // Act
        let before = TheoryLesson.keys.prefix(chords).flatMap { lesson in
            lesson.text.split { !$0.isLetter }.map(String.init).filter(numerals.contains)
        }

        // Assert
        #expect(before.isEmpty)
    }

    @Test func theChordsLessonGivesOpenChordsToPlayAndTiesThemToTheThirds() throws {
        // Act
        let chords = try #require(TheoryLesson.keys.first { $0.id == "keys.chords" })

        // Assert
        #expect(
            chords.text.contains(
                "From a chord’s 1 to its 3 is 4 frets in a major chord and 3 in a minor one"))
        #expect(chords.text.contains("Em, G major’s vi chord, is its relative minor’s home chord"))
        #expect(
            chords.text.hasSuffix(
                "Play I, IV, V, I with open chords in G (G – C – D – G), then D (D – G – A – D), then A (A – D – E – A)."
            ))
    }

    @Test func findingAKeyStartsFromTheBoxTheStudentKnows() throws {
        // Act
        let find = try #require(TheoryLesson.keys.first { $0.id == "keys.find-any-key" })

        // Assert: no shape the Keys lessons haven't taught
        #expect(!find.text.contains("position 1"))
        #expect(
            find.text.contains(
                "Your A minor pentatonic box 1 starts on A, fret 5 of the low E string: slid down to fret 3, it starts on G and plays G minor pentatonic."
            ))
    }

    @Test(arguments: [0, 4, 7, 11])
    func everyLessonHasItsOwnIDWhateverTheHome(home: Int) {
        // Act
        let modes = TheoryLesson.modes(home: PitchClass(home))
        let ids = (TheoryLesson.keys + modes).map(\.id)

        // Assert: the same IDs on every home, none shared
        #expect(Set(ids).count == 16)
        #expect(modes.map(\.id) == TheoryLesson.modes(home: PitchClass(7)).map(\.id))
        #expect(modes.allSatisfy { $0.chapter == .modes })
    }

    @Test func theFirstLessonNotDoneIsNextAlongThePath() {
        // Arrange: the first two Keys lessons done, and a Modes lesson read ahead
        let path = TheoryLesson.keys + TheoryLesson.modes(home: PitchClass(7))
        let done: Set = [path[0].id, path[1].id, path[9].id]

        // Act
        let statuses = path.map { TheoryLesson.status(of: $0, done: done) }

        // Assert
        #expect(
            statuses == [.done, .done, .next] + Array(repeating: .notStarted, count: 6) + [.done]
                + Array(repeating: .notStarted, count: 6))
    }

    @Test func theModesLessonsComeNextOnceTheKeysAreDone() {
        // Arrange
        let done = Set(TheoryLesson.keys.map(\.id))
        let modes = TheoryLesson.modes(home: PitchClass(2))

        // Act
        let first = TheoryLesson.status(of: modes[0], done: done)

        // Assert
        #expect(first == .next)
    }

    /// The page names the lesson next on its view: on Keys the path's,
    /// on Modes the first Modes lesson not done, not Keys lesson 1 while
    /// someone reads the modes ahead.
    @Test(arguments: [
        (TheoryLesson.Chapter.keys, "keys.notes"),
        (.modes, "modes.one-note-changed"),
    ])
    func theNextLessonNamedIsTheViewsOwn(showing chapter: TheoryLesson.Chapter, id: String) {
        // Arrange: nothing done
        let done: Set<String> = []

        // Act
        let next = TheoryLesson.next(showing: chapter, done: done, home: PitchClass(7))

        // Assert
        #expect(next?.id == id)
    }

    @Test func theIntervalsLessonPlaysAFifthThenAMajorThirdOnTheLowEString() throws {
        // Arrange
        let intervals = try #require(TheoryLesson.keys.first { $0.id == "keys.intervals" })

        // Act
        let hear = try #require(intervals.hear)

        // Assert: open E, fret 7, open E, fret 4
        #expect(hear.label == "Hear a Fifth, Then a Major Third")
        #expect(hear.sound == .melody([40, 47, 40, 44]))
        #expect(intervals.text.contains("2 frets up on the next thinner string"))
    }
}
