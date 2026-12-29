import Foundation
import PracticeVocabulary
import SwiftData

/// What one of a person's pedals does: an action (`actionValue`) and the
/// press that does it, a MIDI message (its kind, channel and number) or a
/// page turner's key (its code), theirs alone (`docs/data-model.md`,
/// *PedalAssignment*). `package`, for a test to break its face from
/// another context.
@Model
package final class PedalAssignment {
    /// What sends the press: one of MIDI's kinds, or a key. Its raw
    /// values are the stored ones, which the open's check lists; MIDI's
    /// kinds map to it case by case, so a kind added there doesn't build
    /// until it has one here, never a value the check refuses.
    enum TriggerKind: String, CaseIterable {
        /// A MIDI note on.
        case note
        /// A MIDI control change, a footswitch going down.
        case controlChange
        /// A MIDI program change.
        case programChange
        /// A page turner's key.
        case key

        /// The kind of `midiKind`'s messages.
        init(_ midiKind: MIDITrigger.Kind) {
            switch midiKind {
            case .note: self = .note
            case .controlChange: self = .controlChange
            case .programChange: self = .programChange
            }
        }

        /// MIDI's kind of message; nil for a key.
        var midiKind: MIDITrigger.Kind? {
            switch self {
            case .note: .note
            case .controlChange: .controlChange
            case .programChange: .programChange
            case .key: nil
            }
        }
    }

    /// The identity.
    package var id = UUID()
    /// Whose pedal it is, one way.
    var person: Person
    /// What it does, as a ``ControlAction`` raw value.
    var actionValue = ControlAction.playPause.rawValue
    /// What sends it, as a ``TriggerKind`` raw value.
    var triggerKindValue = TriggerKind.key.rawValue
    /// A MIDI message's channel, 1 to 16; nil for a key.
    package var midiChannel: Int?
    /// A MIDI message's note, controller or program, 0 to 127; nil for a
    /// key.
    var midiNumber: Int?
    /// A key's code; nil for a MIDI message.
    var keyCode: Int?

    /// `trigger` doing `action` for `person`.
    init(person: Person, action: ControlAction, trigger: MIDITrigger) {
        self.person = person
        actionValue = action.rawValue
        triggerKindValue = TriggerKind(trigger.kind).rawValue
        midiChannel = trigger.channel
        midiNumber = trigger.number
    }

    /// `key` doing `action` for `person`.
    init(person: Person, action: ControlAction, key: KeyTrigger) {
        self.person = person
        actionValue = action.rawValue
        triggerKindValue = TriggerKind.key.rawValue
        keyCode = Int(key.keyCode)
    }

    /// What it does; nil for an action this build doesn't know.
    var action: ControlAction? { ControlAction(rawValue: actionValue) }

    /// The MIDI message that does it; nil for a key.
    var midiTrigger: MIDITrigger? {
        guard let kind = TriggerKind(rawValue: triggerKindValue)?.midiKind, let midiChannel,
            let midiNumber
        else { return nil }
        return MIDITrigger(kind: kind, channel: midiChannel, number: midiNumber)
    }

    /// The key that does it; nil for a MIDI message.
    var keyTrigger: KeyTrigger? {
        guard triggerKindValue == TriggerKind.key.rawValue, let keyCode,
            let code = UInt16(exactly: keyCode)
        else { return nil }
        return KeyTrigger(keyCode: code)
    }
}
