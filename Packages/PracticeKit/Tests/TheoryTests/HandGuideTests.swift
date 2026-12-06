import Testing
import Theory

struct HandGuideTests {
    private static func mixolydian() throws -> Scale {
        Scale(key: try #require(PitchClass(name: "G")), type: .mixolydian)
    }

    @Test func aBoxSaysWhereTheHandStartsMovesAndStretches() throws {
        // Act
        let hand = Fretboard.hand(for: try Self.mixolydian(), in: .number(1))

        // Assert: first finger at fret 3 on the low E; up a fret for the G
        // string and again for the B; two whole steps on the low E, A and D
        #expect(hand.startString == 6)
        #expect(hand.start == 3)
        #expect(
            hand.moves == [
                HandGuide.Move(string: 3, frets: 1), HandGuide.Move(string: 2, frets: 1),
            ])
        #expect(hand.stretches == [6, 5, 4])
    }

    @Test func theOpenPositionNeverMoves() throws {
        // Act
        let hand = Fretboard.hand(for: try Self.mixolydian(), in: .open)

        // Assert: one finger a fret from fret 1
        #expect(hand.start == 1)
        #expect(hand.moves.isEmpty)
        #expect(hand.stretches.isEmpty)
    }

    @Test(arguments: ScaleType.allCases)
    func everyMoveAndStretchMatchesTheFingers(type: ScaleType) {
        // Act & Assert: wherever the hand is said to be, the first fretted
        // note on that string sits under the finger the board shows
        for home in 0..<12 {
            let scale = Scale(key: PitchClass(home), type: type)
            for position in [ScalePosition.open] + (1...5).map(ScalePosition.number) {
                let hand = Fretboard.hand(for: scale, in: position)
                let notes = Fretboard.notes(of: scale, in: position).inPosition
                var at = hand.start
                for string in (1...6).reversed() {
                    at += hand.moves.first { $0.string == string }?.frets ?? 0
                    let fretted = notes.filter { $0.string == string && $0.fret > 0 }.min {
                        $0.fret < $1.fret
                    }
                    if let fretted, let finger = fretted.finger {
                        #expect(
                            fretted.fret - finger + 1 == at,
                            "\(scale.name) \(position.name) string \(string)")
                    }
                }
            }
        }
    }
}
