import Controllers
import Foundation
import Observation

/// MIDI pedals and controllers for the whole app: which press does what
/// (kept in the app's settings), learning a new one, and sending each
/// action to the window in front.
@MainActor
@Observable
final class PedalsModel {
    static let settingsKey = "pedalMap"

    private(set) var map: ControllerMap
    /// The action waiting for its pedal to be pressed, while assigning.
    private(set) var learning: ControlAction?
    private(set) var isAvailable = false
    @ObservationIgnored private let listener = MIDIListener()

    init() {
        map =
            UserDefaults.standard.data(forKey: Self.settingsKey)
            .flatMap { try? JSONDecoder().decode(ControllerMap.self, from: $0) } ?? ControllerMap()
    }

    /// Starts listening; MIDI is not used until Settings or a pedal asks.
    func start() {
        listener.onPress = { [weak self] in self?.pressed($0) }
        isAvailable = listener.start()
    }

    /// The connected MIDI sources' names.
    var sources: [String] { listener.sourceNames }

    /// Waits for the next press and makes it do `action`.
    func learn(_ action: ControlAction) {
        start()
        learning = action
    }

    func cancelLearning() { learning = nil }

    func clear(_ action: ControlAction) {
        map.unmap(action)
        save()
    }

    /// A press: assigned while learning, otherwise sent to the window.
    func pressed(_ trigger: MIDITrigger) {
        if let action = learning {
            map.map(trigger, to: action)
            learning = nil
            save()
        } else if let action = map.action(for: trigger) {
            NotificationCenter.default.post(name: .controlAction, object: action.rawValue)
        }
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(map), forKey: Self.settingsKey)
    }
}

extension Notification.Name {
    /// A pedal asked for a ``ControlAction`` (its raw value is the object).
    static let controlAction = Notification.Name("PracticeKitControlAction")
}
