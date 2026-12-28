/// The input of the Mac's sound input that hears the guitar, as Settings
/// chose it: one of an audio interface's jacks. A block holding fewer
/// inputs is read on its last, as a microphone's one.
public struct InputChannel: Hashable, Sendable {
    /// Its place among the inputs, 0 for input 1, as Settings keeps it.
    public let index: Int

    /// The input at `index`, 0 for input 1, as Settings keeps it.
    public init(index: Int) {
        self.index = index
    }

    /// Input 1, a microphone's only input.
    public static let first = InputChannel(index: 0)

    /// The input read among `count` there are: this one, the last for one
    /// past them, the first for a negative one or none.
    func index(among count: Int) -> Int {
        min(max(index, 0), max(count - 1, 0))
    }
}
