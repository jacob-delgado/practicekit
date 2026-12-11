import Testing
import Theory

struct TheoryPageTests {
    private static let gMajor = Key(PitchClass(7))
    private static let cMajor = Key(PitchClass(0))
    private static let gDorian = ModalScale(home: PitchClass(7), mode: .dorian)

    @Test func aKeyChosenWhileTheModesShowShowsThatKeysFamilyFromItsMajor() {
        // Arrange: left on G Dorian, as Learn This Key finds it
        let page = TheoryPage.modes(Self.gDorian)

        // Act: a C major song's key
        let chosen = page.choosing(Self.cMajor)

        // Assert: C's family, not G Dorian under a C chord
        #expect(chosen == .modes(ModalScale(home: PitchClass(0), mode: .ionian)))
        #expect(chosen.key == Self.cMajor)
    }

    @Test func aKeyChosenOnKeysIsShown() {
        // Act
        let chosen = TheoryPage.keys(Self.gMajor).choosing(Self.cMajor)

        // Assert
        #expect(chosen == .keys(Self.cMajor))
    }

    @Test func keysShowsTheParentKeyOfTheModeShown() {
        // Act
        let keys = TheoryPage.modes(Self.gDorian).showing(.keys)

        // Assert: G Dorian has F major's notes
        #expect(keys == .keys(Key(PitchClass(5))))
        #expect(keys.showing == .keys)
    }

    @Test func modesShowsTheKeyFromItsOwnMajor() {
        // Act
        let modes = TheoryPage.keys(Self.gMajor).showing(.modes)

        // Assert
        #expect(modes == .modes(ModalScale(home: PitchClass(7), mode: .ionian)))
        #expect(modes.showing == .modes)
    }

    @Test(arguments: TheoryLesson.Chapter.allCases)
    func showingTheViewShownChangesNothing(chapter: TheoryLesson.Chapter) {
        // Arrange
        let page: TheoryPage =
            switch chapter {
            case .keys: .keys(Self.gMajor)
            case .modes: .modes(Self.gDorian)
            }

        // Act & Assert
        #expect(page.showing(chapter) == page)
    }
}
