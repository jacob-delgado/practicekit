import AppKit
import Controllers
import Foundation
import Journal
import Observation

/// Pedals and controllers for the whole app: which press does what, for
/// each person (kept in the defaults it is handed: the app's settings, or
/// a preview's own), learning a new one, and sending each action to the
/// window in front. MIDI pedals send presses; page-turner pedals type
/// keys, which can be learned the same way.
@MainActor
@Observable
final class PedalsModel {
    static let settingsKey = "pedalMap"

    private(set) var map: ControllerMap
    /// The action waiting for its pedal to be pressed, while assigning.
    private(set) var learning: ControlAction?
    /// Why the last Assign… stopped without a pedal, and for which action,
    /// to show in that action's row: a footer under 15 rows was out of
    /// sight.
    private(set) var learnProblem: LearnProblem?
    private(set) var isAvailable = false
    /// Whose pedals these are; nil before a person is known.
    private(set) var personID: UUID?
    @ObservationIgnored private let listener = MIDIListener()
    /// Where each person's pedals are kept.
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var keyMonitor: Any?
    @ObservationIgnored private var learnTimeout: Task<Void, Never>?

    /// How long Assign… waits for a pedal before saying nothing came.
    /// Under UI test, long enough for a slow runner's next key (2.3 s seen
    /// on CI), short enough that waiting for nothing stays quick.
    static var learnSeconds: Double {
        #if DEBUG
            if UITestLibrary.isActive { return 6 }
        #endif
        return 10
    }

    /// The pedals kept in `defaults`, the app's settings unless a preview
    /// hands it others (``AppSettings/store``, a UI test's own under test).
    init(defaults: UserDefaults = AppSettings.store) {
        self.defaults = defaults
        map = Self.load(key: Self.settingsKey, from: defaults)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handle(event) ? nil : event
        }
    }

    isolated deinit {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
    }

    /// Starts listening; MIDI is not used until Settings or a pedal asks.
    func start() {
        listener.onPress = { [weak self] in self?.pressed($0) }
        isAvailable = listener.start()
    }

    /// The connected MIDI devices, each with when it last sent a press.
    var devices: [(name: String, status: String)] {
        listener.sourceNames.map { ($0, DeviceStatus.text(lastPress: listener.lastPress[$0])) }
    }

    /// Switches to `person`'s pedals. Someone without their own yet starts
    /// from the pedals set up before pedals were kept per person.
    func use(person id: UUID?) {
        guard id != personID else { return }
        personID = id
        cancelLearning()
        // The pedal that sent nothing was the last person's.
        learnProblem = nil
        map =
            id.flatMap { Self.stored(key: Self.key(for: $0), from: defaults) }
            ?? Self.load(key: Self.settingsKey, from: defaults)
    }

    /// Waits for the next press or key and makes it do `action`, for at
    /// most ``learnSeconds``.
    func learn(_ action: ControlAction) {
        start()
        learning = action
        learnProblem = nil
        learnTimeout?.cancel()
        learnTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.learnSeconds))
            guard !Task.isCancelled, let self, self.learning == action else { return }
            self.learning = nil
            let problem = LearnProblem(
                action: action,
                words:
                    "Nothing came from a pedal. A MIDI pedal may need setting to send MIDI; a page turner should be on and paired."
            )
            self.learnProblem = problem
            AccessibilityNotification.Announcement(problem.words).post()
        }
    }

    func cancelLearning() {
        learnTimeout?.cancel()
        learning = nil
    }

    func clear(_ action: ControlAction) {
        map.unmap(action)
        save()
    }

    /// A MIDI press: assigned while learning, otherwise sent to the window.
    func pressed(_ trigger: MIDITrigger) {
        if let action = learning {
            map.map(trigger, to: action)
            finishLearning()
        } else if let action = map.action(for: trigger) {
            send(action)
        }
    }

    /// A key: learned while assigning; a mapped one does its action unless
    /// the person is typing in a field. Returns whether it was used.
    private func handle(_ event: NSEvent) -> Bool {
        if let action = learning {
            if event.keyCode == 53 {  // Escape cancels
                cancelLearning()
            } else {
                map.map(KeyTrigger(keyCode: event.keyCode, name: Self.name(of: event)), to: action)
                finishLearning()
            }
            return true
        }
        let key = KeyTrigger(keyCode: event.keyCode, name: "")
        guard let action = map.action(for: key), !Self.isTyping else { return false }
        send(action)
        return true
    }

    private func finishLearning() {
        learnTimeout?.cancel()
        learning = nil
        save()
    }

    private func send(_ action: ControlAction) {
        NotificationCenter.default.post(name: .controlAction, object: action.rawValue)
    }

    /// Whether a text field has the keyboard: its keys are for typing.
    private static var isTyping: Bool { NSApp.keyWindow?.firstResponder is NSText }

    /// How a key reads in Settings: "Page Down", "→", "F5", "B".
    static func name(of event: NSEvent) -> String {
        let named: [UInt16: String] = [
            123: "←", 124: "→", 125: "↓", 126: "↑", 116: "Page Up", 121: "Page Down",
            115: "Home", 119: "End", 49: "Space", 36: "Return", 48: "Tab",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7",
            100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        ]
        if let name = named[event.keyCode] { return name }
        let characters = event.charactersIgnoringModifiers?.uppercased() ?? ""
        return characters.isEmpty ? "Key \(event.keyCode)" : characters
    }

    private func save() {
        let key = personID.map(Self.key(for:)) ?? Self.settingsKey
        do {
            defaults.set(try JSONEncoder().encode(map), forKey: key)
        } catch {
            // A map of keys and actions always encodes; were it ever not
            // to, the map saved before stays, rather than none.
        }
    }

    /// Forgets `person`'s pedals, kept in `defaults`: they were removed.
    static func forget(_ person: UUID, in defaults: UserDefaults) {
        defaults.removeObject(forKey: key(for: person))
    }

    private static func key(for person: UUID) -> String { "\(settingsKey).\(person.uuidString)" }

    private static func stored(key: String, from defaults: UserDefaults) -> ControllerMap? {
        guard let data = defaults.data(forKey: key) else { return nil }
        do {
            return try JSONDecoder().decode(ControllerMap.self, from: data)
        } catch {
            // A map this version can't read (a newer PracticeKit's) falls
            // back to the shared or default pedals, as a person with none
            // set does.
            return nil
        }
    }

    private static func load(key: String, from defaults: UserDefaults) -> ControllerMap {
        stored(key: key, from: defaults) ?? ControllerMap()
    }
}

extension Notification.Name {
    /// A pedal asked for a ``ControlAction`` (its raw value is the object).
    static let controlAction = Notification.Name("PracticeKitControlAction")
}

/// Why an Assign… stopped without a pedal.
struct LearnProblem {
    /// The action it was for, whose row says so.
    let action: ControlAction
    let words: String
}

/// Each person has their own pedals: a switch to someone else stops
/// teaching one and moves to theirs.
extension PedalsModel: PersonSwitchParticipant {
    func take(_ stage: PersonSwitch.Stage, toward person: Person?) {
        switch stage {
        case .stopping, .saving: break
        case .closing: cancelLearning()
        case .building: use(person: person?.id)
        }
    }
}
