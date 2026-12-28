/// The input of the Mac's sound input that hears the guitar, as Settings
/// chose it: one of an audio interface's inputs, or its first two
/// together, a stereo pedal's or modeler's left and right. A block holding
/// fewer inputs is read on its last, as a microphone's one.
public enum InputChannel: Hashable, Sendable {
    /// One input, 0 for input 1.
    case single(Int)
    /// Inputs 1 and 2, a stereo pedal's or modeler's left and right: My
    /// Pedal's Sound plays them as they are, and everything else hears
    /// them folded to one, their average, as a mono amp would.
    case stereoPair

    /// Input 1, a microphone's only input.
    public static let first = InputChannel.single(0)

    /// The inputs read among `count` there are: one, or a pair's two. One
    /// input past them is read on the last, a negative one or none on the
    /// first; a pair with one input there is read on it alone.
    func inputs(among count: Int) -> (first: Int, second: Int?) {
        switch self {
        case .single(let index): (min(max(index, 0), max(count - 1, 0)), nil)
        case .stereoPair: (0, count > 1 ? 1 : nil)
        }
    }
}

extension InputChannel: RawRepresentable {
    /// "1" for input 1, "2" for input 2, "1+2" for the pair, as Settings
    /// keeps the choice.
    public var rawValue: String {
        switch self {
        case .single(let index): "\(index + 1)"
        case .stereoPair: "1+2"
        }
    }

    /// The input `rawValue` names (``rawValue``); nil for one it doesn't.
    public init?(rawValue: String) {
        if rawValue == "1+2" {
            self = .stereoPair
        } else if let number = Int(rawValue), number > 0 {
            self = .single(number - 1)
        } else {
            return nil
        }
    }
}
