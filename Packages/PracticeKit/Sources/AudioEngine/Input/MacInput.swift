import Observation

/// The input the Mac uses, chosen in System Settings, as the screens
/// beside the guitar show it: its name and how many inputs it has, read
/// as the app opens and again each time the Mac's default input changes,
/// as an audio interface is plugged in or out. Which of its inputs the
/// guitar is in is the app's own choice, an ``InputChannel``. One
/// app-wide, so a Tuner or Play already open offers an interface's inputs
/// as it is plugged in.
@MainActor
@Observable
public final class MacInput {
    /// What a reading of the chosen input found.
    public struct Reading: Equatable, Sendable {
        /// Its name ("Scarlett 2i2 USB", "MacBook Pro Microphone"); nil
        /// with none.
        public let name: String?
        /// How many inputs it has; nil with none.
        public let inputCount: Int?

        /// A reading of `name`, with `inputCount` inputs.
        public init(name: String?, inputCount: Int?) {
            self.name = name
            self.inputCount = inputCount
        }

        /// Whether it has more than one input, for the guitar's to be
        /// chosen among them.
        public var offersAChoice: Bool { (inputCount ?? 0) > 1 }
    }

    /// The latest reading.
    public private(set) var reading: Reading
    @ObservationIgnored private let read: @MainActor () -> Reading
    @ObservationIgnored private var observer: AnyObject?

    /// The Mac's chosen input, read now and again each time it changes.
    public convenience init() {
        self.init(
            read: Self.readMac, watch: { changed in try DefaultInputObserver(changed: changed) })
    }

    /// An input that reads `fixed` and never changes: a preview's, or a UI
    /// test's two-input interface.
    public convenience init(fixed: Reading) {
        self.init(read: { fixed }, watch: { _ in nil })
    }

    /// An input read by `read`, now and each time `watch`'s observer,
    /// kept for as long as this is, tells of a change. One whose change
    /// can't be watched is read once.
    package init(
        read: @escaping @MainActor () -> Reading,
        watch: (@escaping @MainActor @Sendable () -> Void) throws -> AnyObject?
    ) {
        self.read = read
        reading = read()
        do {
            observer = try watch { [weak self] in self?.inputChanged() }
        } catch {
            // Carrying on read once: Core Audio refused to listen, and the
            // screens still show what was read, as before a change.
        }
    }

    /// The Mac's default input changed: read again, and shown anew only
    /// where the reading differs.
    private func inputChanged() {
        let now = read()
        if now != reading { reading = now }
    }

    private static func readMac() -> Reading {
        let input = SoundDevice.defaultInput
        return Reading(name: input?.name, inputCount: input?.inputCount)
    }
}
