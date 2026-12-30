import PracticeVocabulary

/// The presses in what a pedal or controller sends, read a message at a
/// time: a note on with a velocity, a program change, or a controller's
/// value reaching its middle, 64, while it is up. A half-damper or an
/// expression pedal sends many values in one press, and one rested near
/// its middle wavers across 64, so a controller comes up again only once
/// its value falls to 40 or below, far enough that wavering can't, and
/// counts as pressed again only once it has come up, each controller on
/// each channel on its own.
public struct MIDIPresses: Sendable {
    /// The controllers down, as their last values left them.
    private var down: Set<MIDITrigger> = []

    /// The value a controller is pressed at, from up.
    private static let pressedAt: UInt8 = 64
    /// The value a controller comes up at, from down.
    private static let releasedAt: UInt8 = 40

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
            let value = bytes[2]
            if value <= Self.releasedAt { down.remove(controller) }
            guard value >= Self.pressedAt else { return nil }
            return down.insert(controller).inserted ? controller : nil
        case 0xC0:
            return MIDITrigger(kind: .programChange, channel: channel, number: number)
        default:
            return nil
        }
    }
}
