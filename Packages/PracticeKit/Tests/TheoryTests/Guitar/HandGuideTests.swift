import Testing
import Theory

struct HandGuideTests {
    private static func mixolydian() throws -> Scale {
        Scale(key: try #require(PitchClass(name: "G")), type: .mixolydian)
    }

    @Test func aPositionSaysWhereTheHandStartsReachesAndStretches() throws {
        // Arrange
        let dorian = Scale(key: try #require(PitchClass(name: "A")), type: .dorian)

        // Act
        let hand = Fretboard.hand(for: dorian, in: .number(1))

        // Assert: first finger at fret 5 from the low E; it stretches two
        // whole steps on the A string and reaches back to fret 4 for the
        // G string's B
        #expect(hand.startString == 6)
        #expect(hand.start == 5)
        #expect(hand.moves.isEmpty)
        #expect(hand.reaches == [HandGuide.Reach(string: 3, fret: 4)])
        #expect(hand.stretches == [5])
    }

    @Test func theFirstFingerReachesBackAFretForOneNote() throws {
        // Arrange
        let aMinor = Scale(key: try #require(PitchClass(name: "A")), type: .naturalMinor)

        // Act
        let hand = Fretboard.hand(for: aMinor, in: .number(1))

        // Assert: B on the G string at fret 4, the hand staying at fret 5
        #expect(hand.start == 5)
        #expect(hand.reaches == [HandGuide.Reach(string: 3, fret: 4)])
        #expect(hand.moves.isEmpty)
    }

    @Test func boxThreeMovesUpAFretForTheBString() throws {
        // Arrange
        let aMinor = Scale(key: try #require(PitchClass(name: "A")), type: .minorPentatonic)

        // Act
        let hand = Fretboard.hand(for: aMinor, in: .number(3))

        // Assert: from fret 9, up to fret 10 for the B string's 10 and 13
        #expect(hand.start == 9)
        #expect(hand.moves == [HandGuide.Move(string: 2, frets: 1)])
    }

    @Test func theOpenPositionNeverMoves() throws {
        // Act
        let hand = Fretboard.hand(for: try Self.mixolydian(), in: .open)

        // Assert: one finger a fret from fret 1
        #expect(hand.start == 1)
        #expect(hand.moves.isEmpty)
        #expect(hand.stretches.isEmpty)
    }

    @Test func theOpenPositionNamesOnlyTheFingersItUses() throws {
        // Arrange
        let aMajor = Scale(key: try #require(PitchClass(name: "A")), type: .major)

        // Act
        let gMixolydian = Fretboard.hand(for: try Self.mixolydian(), in: .open)
        let major = Fretboard.hand(for: aMajor, in: .open)

        // Assert: G Mixolydian's open notes reach fret 3; A major's fret 4
        #expect(gMixolydian.fingers == [1, 2, 3])
        #expect(major.fingers == [1, 2, 3, 4])
    }

    @Test(arguments: ScaleType.allCases)
    func everyMoveAndStretchMatchesTheFingers(type: ScaleType) {
        // Act & Assert: wherever the hand is said to be, the first fretted
        // note on that string sits under the finger the board shows
        for home in 0..<12 {
            let scale = Scale(key: PitchClass(home), type: type)
            for position in [ScalePosition.open] + ScalePosition.numbered {
                let hand = Fretboard.hand(for: scale, in: position)
                let notes = Fretboard.notes(of: scale, in: position).inPosition
                var at = hand.start
                for string in (1...6).reversed() {
                    at += hand.moves.first { $0.string == string }?.frets ?? 0
                    let reach = hand.reaches.first { $0.string == string }?.fret
                    let fretted = notes.filter { $0.string == string && $0.fret > 0 }.min {
                        $0.fret < $1.fret
                    }
                    if let fretted, let finger = fretted.finger {
                        #expect(
                            fretted.fret - finger + 1 == reach ?? at,
                            "\(scale.name) \(position.name) string \(string)")
                    }
                }
            }
        }
    }

    /// E minor pentatonic's open position is box 1, A minor pentatonic's
    /// first shape, with the nut where the first finger would be; G
    /// major's open position is a shape of its own.
    @Test(arguments: [
        ("E", ScaleType.minorPentatonic, true), ("E", .blues, true), ("G", .major, false),
        ("G", .mixolydian, false), ("A", .minorPentatonic, false),
    ])
    func anOpenPositionThatIsBoxOneSaysSo(key: String, type: ScaleType, isBoxOne: Bool) throws {
        // Arrange
        let scale = Scale(key: try #require(PitchClass(name: key)), type: type)

        // Act
        let atTheNut = Fretboard.isPositionOneAtTheNut(scale)

        // Assert
        #expect(atTheNut == isBoxOne)
    }

    struct SameShape: CustomTestStringConvertible, Sendable {
        let scale: Scale, position: ScalePosition
        let known: Scale, knownPosition: ScalePosition
        let frets: Int?
        var testDescription: String {
            "\(scale.name) \(position.name) from \(known.name) \(knownPosition.name)"
        }
    }

    /// G major pentatonic's position 1 is A minor pentatonic's box 2 five
    /// frets lower, C major pentatonic's box 1 is it on its frets, E blues'
    /// open position is A blues' box 1 at the nut; A minor's box 1 is not
    /// its box 2.
    @Test(arguments: [
        SameShape(
            scale: Scale(key: PitchClass(7), type: .majorPentatonic), position: .number(1),
            known: Scale(key: PitchClass(9), type: .minorPentatonic), knownPosition: .number(2),
            frets: -5),
        SameShape(
            scale: Scale(key: PitchClass(0), type: .majorPentatonic), position: .number(1),
            known: Scale(key: PitchClass(9), type: .minorPentatonic), knownPosition: .number(2),
            frets: 0),
        SameShape(
            scale: Scale(key: PitchClass(4), type: .blues), position: .open,
            known: Scale(key: PitchClass(9), type: .blues), knownPosition: .number(1), frets: -5),
        SameShape(
            scale: Scale(key: PitchClass(9), type: .minorPentatonic), position: .number(1),
            known: Scale(key: PitchClass(9), type: .minorPentatonic), knownPosition: .number(2),
            frets: nil),
    ])
    func aShapeIsKnownWhereverItSits(each: SameShape) {
        // Act
        let frets = Fretboard.shift(
            from: each.known, in: each.knownPosition, to: each.scale, in: each.position)

        // Assert
        #expect(frets == each.frets)
    }
}
