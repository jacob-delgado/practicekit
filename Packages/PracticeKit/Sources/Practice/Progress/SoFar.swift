/// How far a chart or a measure of getting better is from the least it
/// needs to draw or say anything (docs/design.md, *Progress*): "1 of 3
/// sessions so far", where a bare "Not enough yet" left a beginner
/// guessing how long.
public struct SoFar: Equatable, Sendable {
    /// How many there are.
    public let count: Int
    /// The fewest it needs.
    public let needed: Int

    /// `count` of the `needed`.
    public init(_ count: Int, of needed: Int) {
        self.count = count
        self.needed = needed
    }

    /// Whether there are enough.
    public var isEnough: Bool { count >= needed }

    /// "1 of 3 sessions so far", counting `things`, a plural.
    public func said(_ things: String) -> String {
        "\(count) of \(needed) \(things) so far"
    }
}
