import Practice
import Testing
import Theory

struct SongScaleTests {
    private static let gMixolydian = ModalScale(home: PitchClass(7), mode: .mixolydian)

    @Test func aSongsConfirmedKeyIsOfferedInThePathsShape() throws {
        // Act
        let offered = try #require(
            SongScale(
                songName: "Harbor Road", confirmed: Self.gMixolydian, shift: .none, passed: []))

        // Assert: G Mixolydian is on the path, in the open G major shape
        #expect(offered.offer == "The Song's Scale (G Mixolydian)")
        #expect(offered.step == ScaleStep(Scale(key: PitchClass(7), type: .mixolydian), .open))
    }

    @Test func aSongsKeyFollowsItsSavedKeyShiftOffThePathInItsLowestShape() throws {
        // Act: the song played up two frets
        let offered = try #require(
            SongScale(
                songName: "Harbor Road", confirmed: Self.gMixolydian, shift: .up(2), passed: []))

        // Assert
        #expect(offered.offer == "The Song's Scale (A Mixolydian)")
        #expect(offered.step == ScaleStep(Scale(key: PitchClass(9), type: .mixolydian), .open))
    }

    @Test func aSongsKeyOffThePathStartsInAShapeThePersonPassed() throws {
        // Arrange: C major's position 1 passed, A major's shape moved
        let passed: Set = [ScaleStep(Scale(key: PitchClass(0), type: .major), .number(1)).id]

        // Act: the song played up two frets, in A Mixolydian
        let offered = try #require(
            SongScale(
                songName: "Harbor Road", confirmed: Self.gMixolydian, shift: .up(2),
                passed: passed))

        // Assert
        #expect(offered.step == ScaleStep(Scale(key: PitchClass(9), type: .mixolydian), .number(1)))
    }

    @Test(arguments: [nil, ModalScale(home: PitchClass(11), mode: .locrian)])
    func noConfirmedKeyOrNoScaleToDrillOffersNothing(confirmed: ModalScale?) {
        // Act & Assert
        #expect(
            SongScale(songName: "Harbor Road", confirmed: confirmed, shift: .none, passed: [])
                == nil)
    }

    @Test(arguments: [ScalePosition.open, .number(2)])
    func theScaleStepSaysWhenItIsTheSongsScale(position: ScalePosition) throws {
        // Arrange
        let offered = try #require(
            SongScale(
                songName: "Harbor Road", confirmed: Self.gMixolydian, shift: .none, passed: []))
        let practiced = ScaleStep(Scale(key: PitchClass(7), type: .mixolydian), position)

        // Act & Assert: in any shape
        #expect(offered.line(practicing: practiced) == "The scale of Harbor Road's key.")
    }

    @Test func theScaleStepSaysWhereToFindTheSongsScaleWhenItIsNot() throws {
        // Arrange
        let offered = try #require(
            SongScale(
                songName: "Harbor Road", confirmed: Self.gMixolydian, shift: .none, passed: []))
        let practiced = ScaleStep(Scale(key: PitchClass(9), type: .minorPentatonic), .number(1))

        // Act & Assert
        #expect(
            offered.line(practicing: practiced)
                == "Harbor Road is in G Mixolydian: Choose Scale… offers it.")
    }

    @Test func theScaleStepOnTheSongsPentatonicSaysItFits() throws {
        // Arrange
        let offered = try #require(
            SongScale(
                songName: "Harbor Road", confirmed: Self.gMixolydian, shift: .none, passed: []))
        let practiced = ScaleStep(Scale(key: PitchClass(7), type: .majorPentatonic), .number(2))

        // Act & Assert: chosen for the song, in any shape
        #expect(
            offered.line(practicing: practiced)
                == "G major pentatonic fits Harbor Road, which is in G Mixolydian.")
    }

    @Test(arguments: [
        (ModalScale(home: PitchClass(7), mode: .mixolydian), "G major pentatonic"),
        (ModalScale(home: PitchClass(0), mode: .lydian), "C major pentatonic"),
        (ModalScale(home: PitchClass(9), mode: .dorian), "A minor pentatonic"),
        (ModalScale(home: PitchClass(4), mode: .phrygian), "E minor pentatonic"),
    ])
    func aModeWithItsGroundworkLeftNamesThePentatonicThatFitsMeanwhile(
        confirmed: ModalScale, pentatonic: String
    ) throws {
        // Arrange
        let offered = try #require(
            SongScale(songName: "Harbor Road", confirmed: confirmed, shift: .none, passed: []))

        // Act
        let advice = offered.beforeModes(stillToDo: "Modes are best after: C major (position 1).")

        // Assert: the pentatonic's notes all in the mode, so it fits
        #expect(
            advice
                == "Modes are best after: C major (position 1). Until then, \(pentatonic) fits Harbor Road."
        )
    }

    @Test func aModesSongOffersThePentatonicThatFitsToChooseMeanwhile() throws {
        // Arrange
        let offered = try #require(
            SongScale(
                songName: "Harbor Road", confirmed: Self.gMixolydian, shift: .none, passed: []))

        // Act
        let meanwhile = try #require(offered.pentatonic)

        // Assert: its notes all in G Mixolydian, in the path's first shape
        #expect(
            meanwhile.step
                == ScaleStep(Scale(key: PitchClass(7), type: .majorPentatonic), .number(1)))
        #expect(meanwhile.offer == "The Song's Pentatonic (G major pentatonic)")
    }

    @Test(arguments: [
        ModalScale(home: PitchClass(7), mode: .ionian),
        ModalScale(home: PitchClass(9), mode: .aeolian),
    ])
    func aMajorOrMinorSongOffersNoPentatonicBeside(confirmed: ModalScale) throws {
        // Arrange
        let offered = try #require(
            SongScale(songName: "Harbor Road", confirmed: confirmed, shift: .none, passed: []))

        // Act & Assert: its own scale is already where to start
        #expect(offered.pentatonic == nil)
    }

    @Test(arguments: [
        (ModalScale(home: PitchClass(7), mode: .ionian), "Modes are best after: …"),
        (ModalScale(home: PitchClass(7), mode: .mixolydian), nil),
    ])
    func noAdviceWithoutAModeOrWithItsGroundworkDone(
        confirmed: ModalScale, stillToDo: String?
    ) throws {
        // Arrange
        let offered = try #require(
            SongScale(songName: "Harbor Road", confirmed: confirmed, shift: .none, passed: []))

        // Act & Assert
        #expect(offered.beforeModes(stillToDo: stillToDo) == nil)
    }
}
