import Testing
import Theory

struct TheoryPageTests {
    private static let gMajor = Key(PitchClass(7))
    private static let cMajor = Key(PitchClass(0))
    private static let gDorian = ModalScale(home: PitchClass(7), mode: .dorian)
    private static let eMinor = ModalScale(home: PitchClass(4), mode: .aeolian)
    private static let aMinor = ModalScale(home: PitchClass(9), mode: .aeolian)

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

    @Test func aMinorKeyChosenOnTheInnerRingIsShownAsItself() {
        // Act: Em, at G major's place on the circle
        let chosen = TheoryPage.keys(Self.gMajor).choosing(Self.gMajor, on: .relativeMinor)

        // Assert: E minor, not G major
        #expect(chosen == .keys(Self.gMajor, on: .relativeMinor))
        #expect(chosen.modal == Self.eMinor)
        #expect(chosen.modal.everydayName == "E minor")
        #expect(chosen.key == Self.gMajor)
    }

    /// A song's Learn This Key: a minor song opens its own key, on Keys
    /// and on Modes, not the major of its notes; a song in another mode
    /// opens its parent key on Keys, as Keys shows a mode.
    @Test(arguments: [
        (TheoryPage.keys(gMajor), aMinor, TheoryPage.keys(cMajor, on: .relativeMinor)),
        (.modes(gDorian), aMinor, .modes(aMinor)),
        (.keys(gMajor), ModalScale(home: PitchClass(0), mode: .ionian), .keys(cMajor)),
        (.keys(gMajor), ModalScale(home: PitchClass(2), mode: .dorian), .keys(cMajor)),
    ])
    func aSongsKeyIsChosenAsItself(_ page: TheoryPage, songKey: ModalScale, shown: TheoryPage) {
        // Act
        let chosen = page.choosing(songKey)

        // Assert
        #expect(chosen == shown)
    }

    @Test func aMinorKeyShowsItsModesFromItsAeolian() {
        // Act
        let modes = TheoryPage.keys(Self.gMajor, on: .relativeMinor).showing(.modes)

        // Assert: E Aeolian, the natural minor it is
        #expect(modes == .modes(Self.eMinor))
    }

    @Test func keysShowsAnAeolianAsTheMinorKeyItIs() {
        // Act
        let keys = TheoryPage.modes(Self.eMinor).showing(.keys)

        // Assert: E minor, on the inner ring at G major's place
        #expect(keys == .keys(Self.gMajor, on: .relativeMinor))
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

    /// G Ionian's panel shows G major's notes and chords, and E Aeolian's
    /// E minor's, so each answers what its key's page would; another
    /// mode shows its own notes, not its key's.
    @Test(arguments: [
        (
            ModalScale(home: PitchClass(7), mode: .ionian), "What is the key signature of G major?",
            true
        ),
        (ModalScale(home: PitchClass(7), mode: .ionian), "What is the IV chord in D major?", true),
        (
            ModalScale(home: PitchClass(4), mode: .aeolian),
            "What is the key signature of G major?", true
        ),
        (ModalScale(home: PitchClass(4), mode: .aeolian), "What is the ii chord in D major?", true),
        (
            ModalScale(home: PitchClass(7), mode: .mixolydian),
            "What is the key signature of G major?", false
        ),
    ])
    func aYardstickModeAnswersWhatItsKeysPageWould(
        _ modal: ModalScale, prompt: String, isAnswered: Bool
    ) throws {
        // Arrange
        let card = try #require(Cards.all.first { $0.prompt == prompt })

        // Act
        let answers = TheoryPage.modes(modal).answers(card)

        // Assert
        #expect(answers == isAnswered)
    }

    /// G major's page shows G Ionian's notes, and E minor's E Aeolian's, so
    /// each holds back the mode card about its own scale; another mode's
    /// cards stay, as the page doesn't show them.
    @Test(arguments: [
        (Key.Ring.major, "Which notes are in G Ionian?", true),
        (.major, "What is G Ionian better known as?", true),
        (.relativeMinor, "Which notes are in E Aeolian?", true),
        (.major, "Which notes are in G Mixolydian?", false),
    ])
    func aKeysPageAnswersTheModeCardsAboutItsOwnScale(
        on ring: Key.Ring, prompt: String, isAnswered: Bool
    ) throws {
        // Arrange
        let card = try #require(Cards.all.first { $0.prompt == prompt })

        // Act
        let answers = TheoryPage.keys(Self.gMajor, on: ring).answers(card)

        // Assert
        #expect(answers == isAnswered)
    }
}
