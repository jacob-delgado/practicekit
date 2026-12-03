/// A note on the neck: a string, a fret, and the finger that plays it.
public struct FretNote: Equatable, Sendable, Hashable {
    /// The string, 1 (high E) to 6 (low E).
    public let string: Int
    /// The fret; 0 is the open string.
    public let fret: Int
    /// The fretting finger, 1 (index) to 4 (little); nil for an open string
    /// or a note shown only for reference.
    public let finger: Int?
    /// Whether it is the scale's root, drawn so it stands out.
    public let isRoot: Bool

    /// Finger `finger` on fret `fret` of string `string`.
    public init(string: Int, fret: Int, finger: Int?, isRoot: Bool = false) {
        self.string = string
        self.fret = fret
        self.finger = finger
        self.isRoot = isRoot
    }
}
