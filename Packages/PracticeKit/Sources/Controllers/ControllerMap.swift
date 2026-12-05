import Foundation

/// A MIDI message a pedal or controller sends, reduced to what can trigger
/// an action: which kind, on which channel, which number, and whether it
/// is a press (a note or a control above its middle) or a release.
public struct MIDITrigger: Hashable, Codable, Sendable {
    /// The kinds of message that can trigger an action.
    public enum Kind: String, Codable, Sendable {
        case note, controlChange, programChange
    }

    /// The kind of message.
    public let kind: Kind
    /// The channel, 1 to 16.
    public let channel: Int
    /// The note, controller or program number, 0 to 127.
    public let number: Int

    /// A trigger of `kind` on `channel` for `number`.
    public init(kind: Kind, channel: Int, number: Int) {
        self.kind = kind
        self.channel = channel
        self.number = number
    }

    /// The trigger in raw MIDI bytes, if they are a press: note on with a
    /// velocity, a control change at 64 or above (a footswitch going down),
    /// or a program change. Releases and other messages are nil.
    public static func press(in bytes: [UInt8]) -> MIDITrigger? {
        guard let status = bytes.first, status >= 0x80, bytes.count >= 2 else { return nil }
        let channel = Int(status & 0x0F) + 1
        let number = Int(bytes[1] & 0x7F)
        switch status & 0xF0 {
        case 0x90 where bytes.count >= 3 && bytes[2] > 0:
            return MIDITrigger(kind: .note, channel: channel, number: number)
        case 0xB0 where bytes.count >= 3 && bytes[2] >= 64:
            return MIDITrigger(kind: .controlChange, channel: channel, number: number)
        case 0xC0:
            return MIDITrigger(kind: .programChange, channel: channel, number: number)
        default:
            return nil
        }
    }

    /// How it reads in Settings: "CC 64, channel 1".
    public var name: String {
        switch kind {
        case .note: "Note \(number), channel \(channel)"
        case .controlChange: "CC \(number), channel \(channel)"
        case .programChange: "Program \(number + 1), channel \(channel)"
        }
    }
}

/// A key a page-turner pedal sends (they type keys, such as Page Down or
/// an arrow), by its key code. The name is how it read when learned, for
/// Settings; two triggers with the same key code are the same key.
public struct KeyTrigger: Hashable, Codable, Sendable {
    /// The hardware key code.
    public let keyCode: UInt16
    /// How it reads in Settings: "Page Down".
    public let name: String

    /// The key with `keyCode`, called `name`.
    public init(keyCode: UInt16, name: String) {
        self.keyCode = keyCode
        self.name = name
    }

    /// The same key, whatever it was called.
    public static func == (lhs: KeyTrigger, rhs: KeyTrigger) -> Bool { lhs.keyCode == rhs.keyCode }

    /// Hashes the key code alone, as equality compares it.
    public func hash(into hasher: inout Hasher) { hasher.combine(keyCode) }
}

/// What a pedal or controller can do.
public enum ControlAction: String, CaseIterable, Codable, Sendable {
    case playPause, markLoopStart, markLoopEnd, previousSection, nextSection, slower, faster
    case clean, miss, previousStep, nextStep, stopSession
    case previousRig, nextRig, rigA, rigB, rigC, rigD, tuner

    /// The name shown in Settings.
    public var title: String {
        switch self {
        case .playPause: "Play or pause"
        case .markLoopStart: "Mark the loop's start"
        case .markLoopEnd: "Mark the loop's end"
        case .previousSection: "Previous section"
        case .nextSection: "Next section"
        case .slower: "Slower"
        case .faster: "Faster"
        case .clean: "It was clean"
        case .miss: "It wasn't"
        case .previousStep: "Previous step"
        case .nextStep: "Next step"
        case .stopSession: "Stop the session"
        case .previousRig: "Previous rig"
        case .nextRig: "Next rig"
        case .rigA: "Rig A"
        case .rigB: "Rig B"
        case .rigC: "Rig C"
        case .rigD: "Rig D"
        case .tuner: "Tuner"
        }
    }

    /// The rig slot (0 for A to 3 for D) the action chooses, if it chooses one.
    public var rigSlot: Int? {
        switch self {
        case .rigA: 0
        case .rigB: 1
        case .rigC: 2
        case .rigD: 3
        default: nil
        }
    }
}

/// Which trigger does what: built by pressing a pedal and choosing an
/// action, kept in the app's settings.
public struct ControllerMap: Codable, Equatable, Sendable {
    /// Each MIDI trigger's action.
    public private(set) var actions: [MIDITrigger: ControlAction] = [:]
    /// Each page-turner key's action.
    public private(set) var keys: [KeyTrigger: ControlAction] = [:]

    /// No pedals mapped.
    public init() {}

    private enum CodingKeys: String, CodingKey { case actions, keys }

    /// A saved map; one saved before keys could be learned has none.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        actions = try container.decode([MIDITrigger: ControlAction].self, forKey: .actions)
        keys = try container.decodeIfPresent([KeyTrigger: ControlAction].self, forKey: .keys) ?? [:]
    }

    /// What `trigger` does, if anything.
    public func action(for trigger: MIDITrigger) -> ControlAction? { actions[trigger] }

    /// What `key` does, if anything.
    public func action(for key: KeyTrigger) -> ControlAction? { keys[key] }

    /// Makes `trigger` do `action`; a trigger does one thing, and an action
    /// answers to one trigger, MIDI or key, so an earlier one is unmapped.
    public mutating func map(_ trigger: MIDITrigger, to action: ControlAction) {
        unmap(action)
        actions[trigger] = action
    }

    /// Makes `key` do `action`, unmapping what `action` answered to before.
    public mutating func map(_ key: KeyTrigger, to action: ControlAction) {
        unmap(action)
        keys[key] = action
    }

    /// Stops `action` from answering to any trigger.
    public mutating func unmap(_ action: ControlAction) {
        actions = actions.filter { $0.value != action }
        keys = keys.filter { $0.value != action }
    }

    /// What `action` answers to, as it reads in Settings: "CC 64, channel
    /// 1" or "Page Down"; nil when nothing does.
    public func assignment(for action: ControlAction) -> String? {
        trigger(for: action)?.name ?? keys.first { $0.value == action }?.key.name
    }

    /// The trigger mapped to `action`, if any.
    public func trigger(for action: ControlAction) -> MIDITrigger? {
        actions.first { $0.value == action }?.key
    }
}
