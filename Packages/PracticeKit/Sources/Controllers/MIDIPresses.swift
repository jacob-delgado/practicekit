import PracticeVocabulary

/// The presses in what a pedal or controller sends, read a message at a
/// time: a note on with a velocity, a program change, or a controller's
/// value crossing its middle, 64, on the way up. A half-damper or an
/// expression pedal sends many values at 64 and above in one press, and
/// a value going back under 64 is the switch coming up, so a controller
/// counts as pressed again only once it has come up, each controller on
/// each channel on its own.
public struct MIDIPresses: Sendable {
    /// The controllers at 64 or above, as their last values left them.
    private var down: Set<MIDITrigger> = []

    /// Nothing read yet: every controller up.
    public init() {}

    /// The press `bytes` make, if any.
    public mutating func press(in bytes: [UInt8]) -> MIDITrigger? {
        guard let status = bytes.first, status >= 0x80, bytes.count >= 2 else { return nil }
        let channel = Int(status & 0x0F) + 1
        let number = Int(bytes[1] & 0x7F)
        switch status & 0xF0 {
        case 0x90 where bytes.count >= 3 && bytes[2] > 0:
            return MIDITrigger(kind: .note, channel: channel, number: number)
        case 0xB0 where bytes.count >= 3:
            let controller = MIDITrigger(kind: .controlChange, channel: channel, number: number)
            guard bytes[2] >= 64 else {
                down.remove(controller)
                return nil
            }
            return down.insert(controller).inserted ? controller : nil
        case 0xC0:
            return MIDITrigger(kind: .programChange, channel: channel, number: number)
        default:
            return nil
        }
    }
}
