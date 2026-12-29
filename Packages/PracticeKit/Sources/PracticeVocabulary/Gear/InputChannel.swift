/// The input of the Mac's sound input that hears the guitar, as the
/// person practicing chose it in Settings, kept with their preferences:
/// one of an audio interface's inputs, or its first two together, a
/// stereo pedal's or modeler's left and right. A block holding fewer
/// inputs is read on its last, as a microphone's one.
public enum InputChannel: Hashable, Sendable {
    /// One input, 0 for input 1.
    case single(Int)
    /// Inputs 1 and 2, a stereo pedal's or modeler's left and right: My
    /// Pedal's Sound plays them as they are, and everything else hears
    /// them folded to one, their average, as a mono amp would.
    case stereoPair

    /// Input 1, a microphone's only input.
    public static let first = InputChannel.single(0)
}
