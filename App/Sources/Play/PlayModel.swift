import AudioEngine
import Foundation
import Journal
import Observation

/// Play: the guitar live through the person's rig, rigs A to D, and "My
/// pedal's sound" for a hardware modeler. Each person's four rigs are kept
/// in the app's settings.
@MainActor
@Observable
final class PlayModel {
    /// Not playing, playing, or unable to play and why. One value, so it is
    /// never playing with a problem showing.
    enum State: Equatable {
        case stopped, playing
        case unavailable(String)
    }

    private(set) var state = State.stopped
    private(set) var rigs = Rig.starters
    var slot = 0 {
        didSet { player.rig = rigs[slot] }
    }
    var passesThrough = false {
        didSet { player.passesThrough = passesThrough }
    }
    private(set) var level: Float = 0
    @ObservationIgnored private let player = RigPlayer()
    @ObservationIgnored private var personKey = ""

    /// The rig in the chosen slot, changed knob by knob.
    var rig: Rig {
        get { rigs[slot] }
        set {
            rigs[slot] = newValue
            player.rig = newValue
            save()
        }
    }

    static let slotNames = ["A", "B", "C", "D"]

    /// Loads `person`'s rigs.
    func load(for person: Person?) {
        personKey = "rigs-\(person?.id.uuidString ?? "anyone")"
        rigs =
            UserDefaults.standard.data(forKey: personKey)
            .flatMap { try? JSONDecoder().decode([Rig].self, from: $0) } ?? Rig.starters
        player.rig = rigs[slot]
    }

    var isPlaying: Bool { state == .playing }

    /// Whether the input is the Mac's microphone, so headphones are needed.
    var needsHeadphones: Bool { player.inputIsBuiltIn }

    func toggle() {
        if isPlaying {
            player.stop()
            state = .stopped
            return
        }
        do {
            try player.start()
            state = .playing
        } catch {
            state = .unavailable(
                "No guitar input is connected. Plug in your audio interface or choose an input in System Settings > Sound."
            )
        }
    }

    /// Reads the input's level for the meter.
    func poll() {
        level = isPlaying ? player.inputLevel : 0
    }

    func stop() {
        if isPlaying { toggle() }
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(rigs), forKey: personKey)
    }
}
