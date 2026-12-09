import Foundation
import Testing
import Theory

/// A drawn fretboard: a click finds the note drawn under it.
struct FretboardLayoutTests {
    /// A board from the nut, big enough that an open string's ring is
    /// wide: as Theory and Cards draws it on a large window.
    private static let layout = FretboardLayout(
        size: CGSize(width: 1_600, height: 600), frets: 0...12)
    private static let openLowE = FretNote(string: 6, fret: 0, finger: nil)
    private static let secondFret = FretNote(string: 6, fret: 2, finger: 2)

    /// Points across a ring, as fractions of its radius from its center.
    @Test(arguments: [
        CGPoint(x: 0, y: 0), CGPoint(x: -0.9, y: 0), CGPoint(x: 0.9, y: 0),
        CGPoint(x: 0, y: -0.9), CGPoint(x: 0, y: 0.9),
    ])
    func aClickOnAnOpenStringsRingFindsIt(fraction: CGPoint) {
        // Arrange
        let center = Self.layout.center(of: Self.openLowE, as: .shown)
        let radius = Self.layout.radius(of: .shown)
        let click = CGPoint(x: center.x + fraction.x * radius, y: center.y + fraction.y * radius)

        // Act
        let found = Self.layout.note(at: click, shown: [Self.openLowE, Self.secondFret], faded: [])

        // Assert
        #expect(found == Self.openLowE)
    }

    @Test func aFadedOpenStringIsFoundOnItsSmallerRing() {
        // Arrange
        let center = Self.layout.center(of: Self.openLowE, as: .faded)
        let radius = Self.layout.radius(of: .faded)
        let click = CGPoint(x: center.x - 0.9 * radius, y: center.y)

        // Act
        let found = Self.layout.note(at: click, shown: [Self.secondFret], faded: [Self.openLowE])

        // Assert
        #expect(found == Self.openLowE)
    }

    @Test func aClickFarFromEveryNoteFindsNone() {
        // Arrange
        let between = CGPoint(
            x: Self.layout.x(fretLine: 6), y: Self.layout.y(string: 3))

        // Act
        let found = Self.layout.note(
            at: between, shown: [Self.openLowE, Self.secondFret], faded: [])

        // Assert
        #expect(found == nil)
    }
}

/// What a drawn neck shows besides its notes: the strings' names, how much
/// of the neck, and where the inlays go.
struct FretboardNeckTests {
    /// A board the size the quiz and the warm-up draw.
    private static let size = CGSize(width: 620, height: 200)

    @Test func theStringsAreNamedLowToHighWithTheHighStringLowercase() {
        // Act
        let names = (1...6).reversed().map(Fretboard.stringName)

        // Assert
        #expect(names == ["E", "A", "D", "G", "B", "e"])
    }

    @Test func theNamesSitLeftOfAnOpenStringsRing() {
        // Arrange
        let layout = FretboardLayout(size: Self.size, frets: 0...5)
        let open = FretNote(string: 1, fret: 0, finger: nil)

        // Act
        let ringLeft = layout.center(of: open, as: .shown).x - layout.radius(of: .shown)

        // Assert
        #expect(layout.stringNameX > 0)
        #expect(layout.stringNameX + 6 < ringLeft)
    }

    @Test(arguments: [
        [FretNote(string: 6, fret: 3, finger: nil)],
        [FretNote(string: 5, fret: 5, finger: nil), FretNote(string: 4, fret: 7, finger: nil)],
        [FretNote(string: 3, fret: 0, finger: nil), FretNote(string: 2, fret: 8, finger: nil)],
        (5...8).map { FretNote(string: 3, fret: $0, finger: $0 - 4) },
    ])
    func aShapeReachingDownToFretFiveShowsTheNut(notes: [FretNote]) {
        // Act
        let frets = FretboardLayout.frets(showing: notes)

        // Assert
        #expect(frets.lowerBound == 0)
        #expect(frets.upperBound > notes.map(\.fret).max() ?? 0)
    }

    @Test func aShapeHigherUpStartsTwoFretsBelowItsLowestDot() {
        // Arrange
        let notes = [
            FretNote(string: 5, fret: 7, finger: 1), FretNote(string: 4, fret: 9, finger: 3),
        ]

        // Act
        let frets = FretboardLayout.frets(showing: notes)

        // Assert
        #expect(frets.lowerBound == 5)
        #expect(frets.upperBound >= 10)
    }

    @Test func aMutedStringIsCrossedBetweenTheNamesAndTheNeck() {
        // Arrange: a shape up the neck, its low E muted
        let layout = FretboardLayout(size: Self.size, frets: 5...10, muted: [6])

        // Act
        let cross = layout.mutedMark(on: 6)

        // Assert
        #expect(abs(cross.y - layout.y(string: 6)) < 0.01)
        #expect(cross.x > layout.stringNameX + 6)
        #expect(cross.x < layout.x(fretLine: 5) - layout.radius(of: .shown))
    }
}
