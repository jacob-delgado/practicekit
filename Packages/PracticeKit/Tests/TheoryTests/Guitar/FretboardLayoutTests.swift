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
