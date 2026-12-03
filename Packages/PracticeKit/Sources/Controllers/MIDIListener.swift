import CoreMIDI
import Foundation
import Synchronization

/// Listens to every connected MIDI source (pedals, controllers) and hands
/// each press to `onPress` on the main actor.
@MainActor
public final class MIDIListener {
    private var client = MIDIClientRef()
    private var port = MIDIPortRef()
    private let sources = Mutex<[String]>([])
    /// Called with each press.
    public var onPress: (MIDITrigger) -> Void = { _ in }

    /// A listener; nothing is heard until ``start()``.
    public init() {}

    /// The names of the sources it listens to.
    public var sourceNames: [String] { sources.withLock { $0 } }

    /// Starts listening to every source, and to sources plugged in later.
    /// Returns false when MIDI is not available.
    @discardableResult
    public func start() -> Bool {
        guard client == 0 else { return true }
        // Devices plugged in or out: listen to whatever is connected now.
        let changed: MIDINotifyBlock = { [weak self] _ in
            Task { @MainActor in self?.connectAll() }
        }
        let status = MIDIClientCreateWithBlock("PracticeKit" as CFString, &client, changed)
        guard status == noErr else { return false }
        let created = MIDIInputPortCreateWithProtocol(
            client, "PracticeKit input" as CFString, ._1_0, &port
        ) { [weak self] events, _ in
            let presses = Self.presses(in: events)
            guard !presses.isEmpty else { return }
            Task { @MainActor in presses.forEach { self?.onPress($0) } }
        }
        guard created == noErr else { return false }
        connectAll()
        return true
    }

    private func connectAll() {
        var names: [String] = []
        for index in 0..<MIDIGetNumberOfSources() {
            let source = MIDIGetSource(index)
            MIDIPortConnectSource(port, source, nil)
            var name: Unmanaged<CFString>?
            if MIDIObjectGetStringProperty(source, kMIDIPropertyDisplayName, &name) == noErr,
                let name
            {
                names.append(name.takeRetainedValue() as String)
            }
        }
        sources.withLock { $0 = names }
    }

    /// The presses in a list of MIDI 1.0 universal packets.
    nonisolated static func presses(in list: UnsafePointer<MIDIEventList>) -> [MIDITrigger] {
        var presses: [MIDITrigger] = []
        for packet in list.unsafeSequence() {
            let words = withUnsafeBytes(of: packet.pointee.words) { raw in
                Array(raw.bindMemory(to: UInt32.self).prefix(Int(packet.pointee.wordCount)))
            }
            if let bytes = bytes(ofUniversalPacket: words), let press = MIDITrigger.press(in: bytes)
            {
                presses.append(press)
            }
        }
        return presses
    }

    /// The MIDI 1.0 bytes of a universal packet's channel voice message
    /// (message type 2: status, then one or two data bytes); nil for other
    /// packets.
    public nonisolated static func bytes(ofUniversalPacket words: [UInt32]) -> [UInt8]? {
        guard let word = words.first, word >> 28 == 0x2 else { return nil }
        let status = UInt8((word >> 16) & 0xFF)
        let first = UInt8((word >> 8) & 0x7F)
        let second = UInt8(word & 0x7F)
        switch status & 0xF0 {
        case 0xC0, 0xD0: return [status, first]
        default: return [status, first, second]
        }
    }
}
