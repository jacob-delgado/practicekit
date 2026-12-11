import Foundation
import Testing
import Theory

/// A digit on a filled dot: dark or light, whichever reads on the dot's
/// color as the Mac draws it.
struct DotInkTests {
    /// A dot's color as a screenshot measured it, in sRGB 0-255, and the
    /// ink that reads on it.
    struct Dot: Sendable, CustomTestStringConvertible {
        let name: String
        let red: Double
        let green: Double
        let blue: Double
        let ink: DotInk

        var testDescription: String { name }
    }

    @Test(arguments: [
        Dot(name: "orange home", red: 255, green: 141, blue: 40, ink: .dark),
        Dot(name: "blue, light appearance", red: 43, green: 102, blue: 168, ink: .light),
        Dot(name: "blue, dark appearance", red: 79, green: 142, blue: 219, ink: .dark),
        Dot(name: "purple, light appearance", red: 203, green: 48, blue: 224, ink: .dark),
        Dot(name: "graphite", red: 140, green: 140, blue: 140, ink: .dark),
    ])
    func theInkWithMoreContrastIsChosen(dot: Dot) {
        // Act
        let ink = DotInk(
            onLinearRed: Self.linear(dot.red), green: Self.linear(dot.green),
            blue: Self.linear(dot.blue))

        // Assert
        #expect(ink == dot.ink)
    }

    /// An sRGB channel, 0-255, as linear light, as SwiftUI resolves a color.
    private static func linear(_ channel: Double) -> Double {
        let value = channel / 255
        return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
}
