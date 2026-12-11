/// The ink a digit is drawn in on a filled dot of a fretboard or a chord
/// diagram: dark or light, whichever stands out more on the dot's color.
/// The dots' system colors change with the appearance and the Mac's
/// accent color, so no one ink reads on all of them: white is 5.9:1 on
/// the light appearance's blue and 3.4:1 on the dark one's.
public enum DotInk: Sendable, Equatable {
    case dark
    case light

    /// The ink with the higher contrast ratio on a dot whose color, in
    /// linear sRGB, is `red`, `green` and `blue`.
    public init(onLinearRed red: Double, green: Double, blue: Double) {
        let luminance = 0.2126 * red + 0.7152 * green + 0.0722 * blue
        let againstBlack = (luminance + 0.05) / 0.05
        let againstWhite = 1.05 / (luminance + 0.05)
        self = againstBlack >= againstWhite ? .dark : .light
    }
}
