import Foundation
import PracticeVocabulary

/// The presses in what a pedal or controller sends, read a message at a
/// time: a note on with a velocity, a program change, or a controller's
/// value reaching its middle, 64, while it is up. A half-damper or an
/// expression pedal sends many values in one press, and one rested near
/// its middle wavers across 64, so a controller comes up again only once
/// its value falls to 40 or below, far enough that wavering can't, and
/// counts as pressed again only once it has come up, each controller on
/// each channel on its own. Some footswitches send only their "on" value,
/// once a press, and nothing as they come up; a pedal held down sends a
/// value only as it moves, never the same one again after a pause, so the
/// same value of 64 or more sent again after a quarter of a second with
/// nothing else from the controller is a press too. Each source's
/// controllers are its own, as two devices can send the same controller,
/// and Reset All Controllers, which many send as they connect, puts every
/// one of its channel up. A controller first heard at 64 or more is a
/// press: a momentary switch's first, or one spurious press of a pedal
/// resting down.
public struct MIDIPresses: Sendable {
    /// Each controller heard, by source, as its last message left it.
    private var controllers: [SourceController: Controller] = [:]

    /// The value a controller is pressed at, from up.
    private static let pressedAt: UInt8 = 64
    /// The value a controller comes up at, from down.
    private static let releasedAt: UInt8 = 40
    /// How long after the last message a down controller's value sent
    /// again is a press.
    private static let repeatedAfter: TimeInterval = 0.25

    /// Reset All Controllers, a channel mode message.
    private static let resetAllControllers = 121

    /// A controller of a source.
    private struct SourceController: Hashable {
        let source: Int
        let controller: MIDITrigger
    }

    /// A controller as its last message left it.
    private struct Controller {
        var isDown: Bool
        var value: UInt8
        var seconds: TimeInterval
    }

    /// Nothing read yet: every controller up.
    public init() {}

    /// The press `bytes`, sent by `source` at `seconds`, make, if any.
    public mutating func press(
        in bytes: [UInt8], from source: Int, at seconds: TimeInterval
    ) -> MIDITrigger? {
        guard let status = bytes.first, status >= 0x80, bytes.count >= 2 else { return nil }
        let channel = Int(status & 0x0F) + 1
        let number = Int(bytes[1] & 0x7F)
        switch status & 0xF0 {
        case 0x90 where bytes.count >= 3 && bytes[2] > 0:
            return MIDITrigger(kind: .note, channel: channel, number: number)
        case 0xB0 where number == Self.resetAllControllers:
            controllers = controllers.filter {
                $0.key.source != source || $0.key.controller.channel != channel
            }
            return nil
        case 0xB0 where bytes.count >= 3:
            let controller = MIDITrigger(kind: .controlChange, channel: channel, number: number)
            return press(
                of: SourceController(source: source, controller: controller), at: bytes[2],
                sentAt: seconds)
        case 0xC0:
            return MIDITrigger(kind: .programChange, channel: channel, number: number)
        default:
            return nil
        }
    }

    /// Every controller of every source up, as when the devices change.
    public mutating func releaseAll() {
        controllers = [:]
    }

    /// `controller`'s press, if its `value` sent at `seconds` is one.
    private mutating func press(
        of controller: SourceController, at value: UInt8, sentAt seconds: TimeInterval
    ) -> MIDITrigger? {
        let last = controllers[controller]
        let wasDown = last?.isDown ?? false
        let isDown = value >= Self.pressedAt || (wasDown && value > Self.releasedAt)
        controllers[controller] = Controller(isDown: isDown, value: value, seconds: seconds)
        guard value >= Self.pressedAt else { return nil }
        guard let last, wasDown else { return controller.controller }
        let isSentAgain = last.value == value && seconds - last.seconds >= Self.repeatedAfter
        return isSentAgain ? controller.controller : nil
    }
}
