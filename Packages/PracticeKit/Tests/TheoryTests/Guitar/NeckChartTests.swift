import Testing
import Theory

struct NeckChartTests {
    private static let gHome = PitchClass(7)
    private static let mixolydian = NeckChart(ModalScale(home: gHome, mode: .mixolydian))

    /// The dot on the low E string at `fret`: F at 1, G at 3, A at 5, C at 8.
    private static func lowE(_ fret: Int, in dots: [NeckChart.Dot]) -> NeckChart.Dot? {
        dot(string: 6, fret: fret, in: dots)
    }

    private static func dot(string: Int, fret: Int, in dots: [NeckChart.Dot]) -> NeckChart.Dot? {
        dots.first { $0.note.string == string && $0.note.fret == fret }
    }

    @Test func aKeyHasThreeViewsAndAModeFive() {
        // Act
        let key = NeckChart(Key(Self.gHome))

        // Assert
        #expect(key.views == [.notes, .degrees, .homeChord])
        #expect(Self.mixolydian.views == NeckChart.View.allCases)
    }

    @Test func notesMarkHomeAndTheNoteThatMakesTheMode() {
        // Act
        let dots = Self.mixolydian.dots(.notes)

        // Assert: F is Mixolydian's; F♯ (fret 2) isn't in it
        #expect(Self.lowE(1, in: dots)?.mark == .changed)
        #expect(Self.lowE(1, in: dots)?.label == "F")
        #expect(Self.lowE(2, in: dots) == nil)
        #expect(Self.lowE(3, in: dots)?.mark == .home)
        #expect(Self.lowE(3, in: dots)?.note.isRoot == true)
        #expect(Self.lowE(5, in: dots)?.mark == .plain)
    }

    /// C major has no sharp or flat to mark: only home is.
    @Test func cMajorMarksOnlyHome() {
        // Act
        let dots = NeckChart(Key(PitchClass(0))).dots(.notes)

        // Assert
        #expect(Self.lowE(1, in: dots)?.label == "F")
        #expect(Self.lowE(1, in: dots)?.mark == .plain)
        #expect(!dots.contains { $0.mark == .changed })
    }

    /// A key marks the newest sharp or flat of its signature, the one its
    /// step on the circle added, as the sharps' lesson writes it last; the
    /// legend says where it falls, by lessons 4 and 5's rule, a minor key's
    /// against its relative major.
    @Test(arguments: [
        (
            7, Key.Ring.major, 2, "F♯",
            "Diamond: the newest sharp, always the key’s 7th note, a fret below home."
        ),
        (
            2, .major, 9, "C♯",
            "Diamond: the newest sharp, always the key’s 7th note, a fret below home."
        ),
        (5, .major, 6, "B♭", "Diamond: the newest flat, always the key’s 4th note."),
        (
            7, .relativeMinor, 2, "F♯",
            "Diamond: the newest sharp, the 7th of G major, its relative major, and here E minor’s 2nd."
        ),
        (
            5, .relativeMinor, 6, "B♭",
            "Diamond: the newest flat, the 4th of F major, its relative major, and here D minor’s 6th."
        ),
    ])
    func aKeyMarksItsNewestSharpOrFlat(
        tonic: Int, ring: Key.Ring, lowEFret: Int, newest: String, legend: String
    ) {
        // Arrange
        let chart = NeckChart(Key(PitchClass(tonic)), on: ring)

        // Act
        let dots = chart.dots(.notes)

        // Assert
        #expect(Self.lowE(lowEFret, in: dots)?.label == newest)
        #expect(Self.lowE(lowEFret, in: dots)?.mark == .changed)
        #expect(Set(dots.filter { $0.mark == .changed }.map(\.label)) == [newest])
        #expect(chart.legend(.notes) == legend)
        #expect(
            chart.markedAre == "\(newest): the newest \(newest.hasSuffix("♭") ? "flat" : "sharp")")
    }

    /// The home chord view shows the chord alone: the newest sharp isn't
    /// one of its notes to lean on, as a mode's diamond is.
    @Test func aKeysHomeChordLeavesItsNewestSharpOut() {
        // Act
        let dots = NeckChart(Key(Self.gHome)).dots(.homeChord)

        // Assert
        #expect(!dots.contains { $0.mark == .changed })
        #expect(!dots.contains { $0.label == "F♯" })
    }

    @Test func aMinorKeyIsMarkedFromItsOwnHome() throws {
        // Act: E minor, at G major's place on the circle
        let chart = NeckChart(Key(Self.gHome), on: .relativeMinor)
        let dots = chart.dots(.degrees)

        // Assert: E is home, G its ♭3, and only a key's three views
        #expect(chart.views == [.notes, .degrees, .homeChord])
        #expect(Self.lowE(0, in: dots)?.mark == .home)
        #expect(Self.lowE(3, in: dots)?.mark == .plain)
        #expect(Self.lowE(3, in: dots)?.label == "♭3")
        #expect(chart.legend(.homeChord) == "The home chord, Em, where it sits.")
    }

    @Test func degreesAreCountedAgainstMajor() {
        // Act
        let dots = Self.mixolydian.dots(.degrees)

        // Assert
        #expect(Self.lowE(1, in: dots)?.label == "♭7")
        #expect(Self.lowE(3, in: dots)?.label == "1")
    }

    @Test func dorians6thIsMarkedAsMajorHasItOnItsDotAndInWordsInItsLegend() throws {
        // Arrange: G Dorian, whose E is minor's E♭ raised
        let dorian = NeckChart(ModalScale(home: Self.gHome, mode: .dorian))

        // Act
        let dots = dorian.dots(.degrees)
        let legend = try #require(dorian.legend(.degrees))

        // Assert: E on the low string at fret 0, its dot a degree against
        // major as every other is, never a natural sign beside a sharp
        // note (F♯ Dorian's D♯)
        #expect(Self.lowE(0, in: dots)?.label == "6")
        #expect(
            legend.hasSuffix(
                "The diamond is E, the raised 6th, marked 6 as in major, where minor has ♭6."),
            "\(legend)")
    }

    @Test func theHomeChordShowsItsNotesAndTheNoteThatMakesTheMode() {
        // Act
        let dots = Self.mixolydian.dots(.homeChord)

        // Assert: G, B and D, and F; nothing else
        let pitches = Set(dots.map { Fretboard.pitch(string: $0.note.string, fret: $0.note.fret) })
        #expect(pitches == Set([7, 11, 2, 5].map(PitchClass.init)))
        #expect(Self.lowE(3, in: dots)?.label == "R")
        #expect(Self.lowE(7, in: dots)?.label == "3")
        #expect(Self.lowE(1, in: dots)?.mark == .changed)
    }

    @Test(arguments: [
        (Mode.dorian, ["R", "♭3", "5"]), (.locrian, ["R", "♭3", "♭5"]), (.lydian, ["R", "3", "5"]),
    ])
    func theHomeChordsNotesAreNamedAsTheyAre(mode: Mode, labels: [String]) {
        // Arrange: G, B or B♭, and D or D♭ on the low E string
        let chart = NeckChart(ModalScale(home: Self.gHome, mode: mode))

        // Act
        let dots = chart.dots(.homeChord)

        // Assert
        let third = Self.lowE(6, in: dots) ?? Self.lowE(7, in: dots)
        let fifth = Self.lowE(10, in: dots) ?? Self.lowE(9, in: dots)
        #expect([Self.lowE(3, in: dots), third, fifth].map { $0?.label } == labels)
    }

    @Test func untilTheChordsPlayTheTargetsAreTheHomeChords() {
        // Act
        let dots = Self.mixolydian.dots(.targets)

        // Assert: G is G's; A is the rest of the scale; F stays the diamond
        #expect(Self.lowE(3, in: dots)?.mark == .target)
        #expect(Self.lowE(5, in: dots)?.mark == .rest)
        #expect(Self.lowE(1, in: dots)?.mark == .changed)
    }

    @Test func overAChordTheTargetsAreItsNotes() throws {
        // Arrange: Mixolydian's loop is G, then F over G
        let fOverG = try #require(
            ModeGuide.backing(of: ModalScale(home: Self.gHome, mode: .mixolydian)).last)

        // Act
        let dots = Self.mixolydian.dots(.targets, over: fOverG)

        // Assert: A and C are F's; G is not
        #expect(Self.lowE(5, in: dots)?.mark == .target)
        #expect(Self.lowE(8, in: dots)?.mark == .target)
        #expect(Self.lowE(3, in: dots)?.mark == .rest)
        #expect(Self.lowE(1, in: dots)?.mark == .changed)
    }

    @Test func fromThePentatonicTheNotesItAddsAreSquares() {
        // Act
        let dots = Self.mixolydian.dots(.fromPentatonic)

        // Assert: G major pentatonic's box, plus C and F; F is what makes it Mixolydian
        #expect(Self.dot(string: 5, fret: 3, in: dots)?.mark == .added)
        #expect(Self.dot(string: 5, fret: 3, in: dots)?.label == "C")
        #expect(Self.dot(string: 4, fret: 3, in: dots)?.mark == .changed)
        #expect(Self.lowE(5, in: dots)?.mark == .plain)
        #expect(Self.lowE(3, in: dots)?.mark == .home)
    }

    @Test func fromThePentatonicOneBoxIsBrightAndTheRestFaded() {
        // Arrange: G major pentatonic's first box
        let box = Fretboard.frets(
            of: Scale(key: Self.gHome, type: .majorPentatonic), in: .number(1))

        // Act
        let dots = Self.mixolydian.dots(.fromPentatonic)

        // Assert
        let outside = dots.filter { !box.contains($0.note.fret) }
        #expect(!outside.isEmpty)
        #expect(outside.allSatisfy { $0.mark == .rest })
        #expect(dots.filter { box.contains($0.note.fret) }.allSatisfy { $0.mark != .rest })
    }

    @Test func aBoxPastTheTwelfthFretWidensTheNeck() {
        // Arrange: D minor pentatonic's first box starts at fret 10
        let dorian = NeckChart(ModalScale(home: PitchClass(2), mode: .dorian))
        let box = Fretboard.frets(
            of: Scale(key: PitchClass(2), type: .minorPentatonic), in: .number(1))

        // Act
        let frets = dorian.frets(.fromPentatonic)
        let dots = dorian.dots(.fromPentatonic)

        // Assert: the whole box is on the neck, and the other views stop at 12
        #expect(frets == 0...box.upperBound)
        #expect(box.upperBound > 12)
        #expect(dots.contains { $0.note.fret == box.upperBound && $0.mark != .rest })
        #expect(dorian.frets(.notes) == 0...12)
    }

    @Test func locrianGrowsFromNoPentatonic() {
        // Arrange
        let locrian = NeckChart(ModalScale(home: PitchClass(11), mode: .locrian))

        // Act
        let dots = locrian.dots(.fromPentatonic)

        // Assert
        #expect(!dots.contains { $0.mark == .added })
        #expect(locrian.legend(.fromPentatonic) == "Locrian’s flat 5th is in neither pentatonic.")
    }

    @Test(arguments: [
        (NeckChart.View.notes, "Diamond: F, the ♭7, what makes it Mixolydian."),
        (.degrees, "Degrees against major: 1 is home. The diamond is F, the ♭7."),
        (
            .homeChord,
            "The home chord, G, where it sits, and the diamond: F, the ♭7, the note to lean on over it."
        ),
        (
            .targets,
            "Start the backing chords and the targets follow each chord. Now the home chord, G: bright, its notes to land on; the diamond, F, the ♭7; faded, the rest of the scale."
        ),
        (
            .fromPentatonic,
            "The major pentatonic's position 1 (the minor pentatonic's box 2 shape), moved to G, bright. Index finger at fret 2, one finger per fret. It adds C, marked by squares, and F, the diamond: the ♭7 that makes it Mixolydian. Faded: the rest of the scale."
        ),
    ])
    func eachViewSaysWhatItShows(view: NeckChart.View, legend: String) {
        // Act & Assert
        #expect(Self.mixolydian.legend(view) == legend)
    }

    @Test func overAChordTheLegendNamesIt() throws {
        // Arrange
        let fOverG = try #require(
            ModeGuide.backing(of: ModalScale(home: Self.gHome, mode: .mixolydian)).last)

        // Act
        let legend = Self.mixolydian.legend(.targets, over: fOverG)

        // Assert
        #expect(
            legend
                == "Now F/G: bright, its notes to land on; the diamond, F, the ♭7; faded, the rest of the scale."
        )
    }

    /// The key under the neck already says orange is home, so C major's
    /// notes need no sentence; a key's degrees name its diamond, and its
    /// home chord has none.
    @Test func aKeysLegendsNameOnlyItsNewestSharp() {
        // Arrange
        let cMajor = NeckChart(Key(PitchClass(0)))
        let gMajor = NeckChart(Key(Self.gHome))

        // Act & Assert
        #expect(cMajor.legend(.notes) == nil)
        #expect(cMajor.markedAre == nil)
        #expect(
            gMajor.legend(.degrees)
                == "Degrees against major: 1 is home. The diamond is F♯, the newest sharp.")
        #expect(gMajor.legend(.homeChord) == "The home chord, G, where it sits.")
    }

    /// A mode's diamond is the note that makes it, as its key says.
    @Test func aModesMarkedNotesAreWhatMakeIt() {
        // Arrange
        let mixolydian = ModalScale(home: Self.gHome, mode: .mixolydian)

        // Act
        let markedAre = NeckChart(mixolydian).markedAre

        // Assert
        #expect(markedAre == mixolydian.whatMakesIt)
    }

    /// The squares are what the mode adds to the pentatonic, named by the
    /// mode, as "the notes the full scale adds" fit the diamond too.
    @Test func theSquaresAreNamedByTheModeThatAddsThem() {
        // Act
        let mixolydian = Self.mixolydian.addedAre
        let key = NeckChart(Key(PitchClass(7))).addedAre

        // Assert
        #expect(mixolydian == "Not in G major pentatonic: added by G Mixolydian")
        #expect(key == nil)
    }

    @Test func majorFromItsPentatonicAddsTwoSquares() {
        // Act
        let legend = NeckChart(ModalScale(home: Self.gHome, mode: .ionian)).legend(.fromPentatonic)

        // Assert
        #expect(
            legend
                == "The major pentatonic's position 1 (the minor pentatonic's box 2 shape), moved to G, bright. Index finger at fret 2, one finger per fret. It adds C and F♯, the squares. Faded: the rest of the scale."
        )
    }

    @Test func aDarkModeGrowsFromTheMinorPentatonicsBoxOne() {
        // Act
        let legend = NeckChart(ModalScale(home: PitchClass(2), mode: .dorian)).legend(
            .fromPentatonic)

        // Assert: and where the hand sits, the box run past the 12th fret
        #expect(
            legend?.hasPrefix(
                "The minor pentatonic's box 1, moved to D, bright. Index finger at fret 10, one finger per fret."
            ) == true)
    }

    /// A box has no open strings, so the hand is always somewhere on the
    /// neck, and a box of four frets has a finger for each.
    @Test(arguments: Mode.allCases.filter { $0 != .locrian })
    func everyBoxSaysWhereTheIndexFingerSits(mode: Mode) {
        // Act
        let legends = (0..<12).compactMap { home in
            NeckChart(ModalScale(home: PitchClass(home), mode: mode)).legend(.fromPentatonic)
        }

        // Assert
        #expect(legends.count == 12)
        #expect(legends.allSatisfy { $0.contains("Index finger at fret ") })
        #expect(!legends.contains { $0.contains("at fret 0") })
    }
}
