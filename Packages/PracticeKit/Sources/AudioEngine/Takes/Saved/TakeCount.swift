/// Everyone's takes of a song, counted by who recorded them, for what
/// goes with its folder and to say others' show only to them: never
/// listed. ``TakeFiles/count(in:practicing:among:)`` counts them.
public struct TakeCount: Equatable, Sendable {
    /// Every take, whoever's.
    public var all: Int
    /// The person practicing's.
    public var yours: Int
    /// The other people's, among the people now.
    public var others: Int
    /// How many of the other people recorded them.
    public var otherPeople: Int

    /// `all` takes, `yours` of them the person practicing's, `others` by
    /// `otherPeople` other people among the people now.
    public init(all: Int = 0, yours: Int = 0, others: Int = 0, otherPeople: Int = 0) {
        self.all = all
        self.yours = yours
        self.others = others
        self.otherPeople = otherPeople
    }
}
