import Testing
import Theory

struct TheoryLessonTests {
    @Test func theKeysChapterComesFirstWithNineLessons() {
        // Act
        let keys = TheoryLesson.keys

        // Assert
        #expect(keys.map(\.chapter) == Array(repeating: .keys, count: 9))
        #expect(keys[5].title == "Every major key has a relative minor")
        #expect(keys.first?.title == "Notes and half steps")
        #expect(keys[7].title == "Find any key on the neck")
        #expect(keys.last?.title == "Find a song’s key")
    }

    /// The Keys chapter ends on a task with the person's own songs: hear
    /// the chord a song rests on, then find the key whose chord row holds
    /// its chords, as the songs listed under a key show.
    @Test func theLastKeysLessonFindsASongsKeyByItsHomeChordAndItsRow() throws {
        // Act
        let find = try #require(TheoryLesson.keys.first { $0.id == "keys.find-a-songs-key" })

        // Assert
        #expect(find.text.contains("the chord it rests on"))
        #expect(find.text.contains("chord row"))
        #expect(find.text.contains("Your songs that use"))
        #expect(find.hear == nil)
    }

    /// The same four chords make G major's row and E minor's, so lesson 9
    /// finds the key by the chord a song keeps coming back to, and calls
    /// a minor song's major V minor's own, not borrowed.
    @Test func theLastKeysLessonFindsTheKeyByTheChordASongComesBackTo() throws {
        // Act
        let find = try #require(TheoryLesson.keys.first { $0.id == "keys.find-a-songs-key" })

        // Assert
        #expect(
            find.text.contains(
                "A song that plays G, C, D and Em and keeps coming back to G is in G major: its row holds all four, I, IV, V and vi. One that keeps coming back to Em is in E minor, the same row from E."
            ))
        #expect(
            find.text.contains(
                "One chord outside the row, as E or E7 in a song in A minor (the major V, its G♯ pulling up to A), doesn’t change the key."
            ))
        #expect(!find.text.contains("borrowed"))
    }

    /// Lesson 7 sends the student to the Keys row's own Sevenths, says
    /// what a 7 alone means, and names the four-chord loop its button
    /// plays.
    @Test func theChordsLessonNamesTheRowsSeventhsAndTheLoop() throws {
        // Act
        let chords = try #require(TheoryLesson.keys.first { $0.id == "keys.chords" })

        // Assert
        #expect(
            chords.text.contains(
                "stack one more, the 7, and it’s a seventh chord: Sevenths over the chord row shows them, Gmaj7 on I and D7 on V. A chord written 7 alone, D7 or A7, has a ♭7th, a fret below the 7th of its root’s own major scale: D major’s 7th is C♯, so D7 holds C, G major’s own note, which is why D7 fits G as its V. One written maj7 has that major scale’s 7th itself: Gmaj7 holds F♯."
            ))
        #expect(
            chords.text.contains(
                "Hear the Four-Chord Loop plays I, V, vi and IV, G, D, Em and C in G major: the loop of four chords so many songs ride."
            ))
        #expect(!chords.text.contains("Modes view"))
    }

    /// Lesson 2 says why G major's 7th is F♯, not G♭, where it first
    /// needs a sharp; lesson 6 names natural minor without the Hear
    /// buttons of lessons still to come.
    @Test func theEarlyLessonsSayOnlyWhatTheStudentHasMet() throws {
        // Act
        let steps = try #require(TheoryLesson.keys.first { $0.id == "keys.major-scale" })
        let minor = try #require(TheoryLesson.keys.first { $0.id == "keys.relative-minor" })

        // Assert
        #expect(steps.text.contains("F♯ not G♭ because a key writes each letter once"))
        #expect(minor.text.contains("natural minor, the plain minor scale."))
        #expect(!minor.text.contains("Hear buttons"))
    }

    /// The sharps' lesson leans on "the new key's 7th note", so the steps
    /// that number a scale's notes come first, with the scale to play.
    @Test func theMajorScalesStepsComeBeforeTheSharpsLeanOnItsSeventh() throws {
        // Arrange
        let keys = TheoryLesson.keys

        // Act
        let steps = try #require(keys.firstIndex { $0.text.contains("W-W-H-W-W-W-H") })
        let sharps = try #require(keys.firstIndex { $0.id == "keys.sharps" })

        // Assert: before, numbered, and E major up the low E string from
        // the open string to hear, drawn with its steps
        #expect(steps < sharps)
        #expect(keys[steps].text.contains("G is 1, A 2, B 3, C 4, D 5, E 6, F♯ 7"))
        #expect(keys[steps].hear?.label == "Hear E Major Up the Low E String")
        #expect(keys[steps].hear?.sound == .melody([40, 42, 44, 45, 47, 49, 51, 52]))
        #expect(keys[steps].figure == .majorScaleSteps)
    }

    /// Intervals are named by the scale's numbers, so the scale comes
    /// second, tied to lesson 1's half steps, and the intervals third.
    @Test func theMajorScaleComesSecondAndTheIntervalsNameItsNumbers() throws {
        // Act
        let ids = TheoryLesson.keys.prefix(3).map(\.id)
        let scale = try #require(TheoryLesson.keys.first { $0.id == "keys.major-scale" })
        let intervals = try #require(TheoryLesson.keys.first { $0.id == "keys.intervals" })

        // Assert
        #expect(ids == ["keys.notes", "keys.major-scale", "keys.intervals"])
        #expect(
            scale.text.contains(
                "C major is the natural notes: lesson 1’s E to F and B to C are its 3 to 4 and 7 to 8."
            ))
        #expect(
            intervals.text.hasPrefix("Intervals take their names from the major scale’s numbers"))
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

    /// E minor's chords show as ♭III, ♭VI and ♭VII beside the circle, so
    /// the lesson on numerals says what they count against.
    @Test func theChordsLessonNumbersAMinorKeysChordsAgainstTheMajorOnItsHome() throws {
        // Act
        let chords = try #require(TheoryLesson.keys.first { $0.id == "keys.chords" })

        // Assert
        #expect(
            chords.text.contains(
                "A minor key’s chords are numbered against the major on its home: Em is i, and E minor’s G, C and D are ♭III, ♭VI and ♭VII, a fret below E major’s G♯, C♯ and D♯."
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
        #expect(Set(ids).count == 17)
        #expect(modes.map(\.id) == TheoryLesson.modes(home: PitchClass(7)).map(\.id))
        #expect(modes.allSatisfy { $0.chapter == .modes })
    }

    @Test func theFirstLessonNotDoneIsNextAlongThePath() {
        // Arrange: the first two Keys lessons done, and a Modes lesson read ahead
        let path = TheoryLesson.keys + TheoryLesson.modes(home: PitchClass(7))
        let done: Set = [path[0].id, path[1].id, path[10].id]

        // Act
        let statuses = path.map { TheoryLesson.status(of: $0, done: done) }

        // Assert
        #expect(
            statuses == [.done, .done, .next] + Array(repeating: .notStarted, count: 7) + [.done]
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

    /// The relative minor's lesson plays the same notes over two homes:
    /// G major over a drone on G, then from E to E over a drone on E, the
    /// first "same notes, new home", which the Modes lessons build on.
    @Test func theRelativeMinorLessonPlaysTheSameNotesOverGThenE() throws {
        // Arrange
        let relative = try #require(
            TheoryLesson.keys.first { $0.id == "keys.relative-minor" })

        // Act
        let hear = try #require(relative.hear)

        // Assert
        #expect(hear.label == "Hear G Major’s Notes over G, Then over E")
        #expect(
            hear.sound
                == .overDrones([
                    [55, 57, 59, 60, 62, 64, 66, 67], [52, 54, 55, 57, 59, 60, 62, 64],
                ]))
    }

    /// Lesson 1 said nothing sits between E and F, so the sharps' lesson
    /// says where E♯ is played before the circle shows it.
    @Test func theSharpsLessonSaysWhereESharpIsPlayed() throws {
        // Act
        let sharps = try #require(TheoryLesson.keys.first { $0.id == "keys.sharps" })

        // Assert
        #expect(
            sharps.text.contains(
                "F♯ major’s sixth sharp is E♯, played at F’s fret: a key writes each letter once, so F♯ major’s 7th is E♯, not F."
            ))
    }

    /// The Hear buttons say "Natural Minor" and the chord row "Triads" and
    /// "Sevenths", so a lesson names each before the page leans on it.
    @Test func theKeysLessonsNameNaturalMinorTriadsAndSevenths() throws {
        // Arrange
        let lessons = TheoryLesson.keys

        // Act
        let minor = try #require(lessons.first { $0.id == "keys.relative-minor" })
        let chords = try #require(lessons.first { $0.id == "keys.chords" })

        // Assert
        #expect(minor.text.contains("E minor is G major’s notes from E to E: natural minor,"))
        #expect(chords.text.contains("Three notes stacked so are a triad"))
        #expect(chords.text.contains("stack one more, the 7, and it’s a seventh chord"))
    }

    /// Each interval the lesson names has a tune to hear it by.
    @Test func theIntervalsLessonGivesATuneForEachInterval() throws {
        // Act
        let intervals = try #require(TheoryLesson.keys.first { $0.id == "keys.intervals" })

        // Assert
        #expect(intervals.text.contains("the fourth the first two notes of “Here Comes the Bride”"))
        #expect(intervals.text.contains("the minor third the first two notes of “Greensleeves”"))
    }
}
