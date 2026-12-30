import CoreMIDI
import Foundation
import PracticeVocabulary
import Synchronization

/// Listens to every connected MIDI source (pedals, controllers) and hands
/// each press to `onPress` on the main actor.
@MainActor
public final class MIDIListener {
    private var client = MIDIClientRef()
    private var port = MIDIPortRef()
    private let sources = Mutex<[String]>([])
    /// The presses read so far, on CoreMIDI's thread, where a pedal's
    /// messages arrive in order.
    private let reading = Mutex(MIDIPresses())
    /// Called with each press.
    public var onPress: (MIDITrigger) -> Void = { _ in }
    /// When each source (by name) last sent a press; a source that has sent
    /// nothing, such as a pedal not in MIDI mode, is absent.
    public private(set) var lastPress: [String: Date] = [:]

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
        ) { [weak self] events, source in
            // Each source was connected with its index (plus one) as its
            // reference, so a press says where it came from.
            let index = source.map { Int(bitPattern: $0) - 1 } ?? -1
            guard
                let presses = self?.reading.withLock({
                    Self.presses(in: events, from: index, reading: &$0)
                }),
                !presses.isEmpty
            else { return }
            Task { @MainActor in
                if let self, index >= 0, index < self.sourceNames.count {
                    self.lastPress[self.sourceNames[index]] = .now
                }
                presses.forEach { self?.onPress($0) }
            }
        }
        guard created == noErr else { return false }
        connectAll()
        return true
    }

    /// Listens to every source connected now, each by its index, which
    /// may now name another source, so every controller starts up again.
    private func connectAll() {
        reading.withLock { $0.releaseAll() }
        var names: [String] = []
        for index in 0..<MIDIGetNumberOfSources() {
            let source = MIDIGetSource(index)
            MIDIPortConnectSource(port, source, UnsafeMutableRawPointer(bitPattern: index + 1))
            var name: Unmanaged<CFString>?
            if MIDIObjectGetStringProperty(source, kMIDIPropertyDisplayName, &name) == noErr,
                let name
            {
                names.append(name.takeRetainedValue() as String)
            }
        }
        sources.withLock { $0 = names }
    }

    /// The presses in a list of MIDI 1.0 universal packets from `source`,
    /// read on from `reading`.
    nonisolated private static func presses(
        in list: UnsafePointer<MIDIEventList>, from source: Int, reading: inout MIDIPresses
    ) -> [MIDITrigger] {
        var presses: [MIDITrigger] = []
        for packet in list.unsafeSequence() {
            let words = withUnsafeBytes(of: packet.pointee.words) { raw in
                Array(raw.bindMemory(to: UInt32.self).prefix(Int(packet.pointee.wordCount)))
            }
            if let bytes = bytes(ofUniversalPacket: words),
                let press = reading.press(
                    in: bytes, from: source, at: seconds(of: packet.pointee.timeStamp))
            {
                presses.append(press)
            }
        }
        return presses
    }

    /// When a packet was sent, in seconds of the host's clock: now for one
    /// stamped 0, as a source sending as it plays leaves it.
    nonisolated private static func seconds(of stamp: MIDITimeStamp) -> TimeInterval {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        let ticks = stamp == 0 ? mach_absolute_time() : stamp
        return Double(ticks) * Double(timebase.numer) / Double(timebase.denom) / 1e9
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

/// How a MIDI device's activity reads in Settings, so a pedal that sends
/// nothing (one not set to send MIDI) is plain to see.
public enum DeviceStatus {
    /// "nothing received yet", "pressed just now" or "last pressed 2 min
    /// ago", from when it last sent a press.
    public static func text(lastPress: Date?, now: Date = .now) -> String {
        guard let lastPress else { return "nothing received yet" }
        let seconds = now.timeIntervalSince(lastPress)
        if seconds < 60 { return "pressed just now" }
        return "last pressed \(Int(seconds / 60)) min ago"
    }
}
