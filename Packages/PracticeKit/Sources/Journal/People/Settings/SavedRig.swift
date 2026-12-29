import Foundation
import PracticeVocabulary
import SwiftData

/// One of a person's four rigs, A to D, as they set it: their own, kept
/// once they change any of the four, which keeps all four
/// (`docs/data-model.md`, *SavedRig*). `package`, for a test to break
/// the rule of all four from another context.
@Model
package final class SavedRig {
    /// The identity.
    package var id = UUID()
    /// Whose rig it is, one way.
    var person: Person
    /// The slot, as a ``RigSlot`` raw value.
    var slotValue = RigSlot.rigA.rawValue
    /// The rig's name.
    var name = ""
    /// The gate's switch and threshold.
    var gateIsOn = Rig(name: "").gate.isOn
    var gateThreshold = Rig(name: "").gate.threshold
    /// The drive's switch and knobs.
    var driveIsOn = Rig(name: "").drive.isOn
    var drive = Rig(name: "").drive.drive
    var driveTone = Rig(name: "").drive.tone
    var driveLevel = Rig(name: "").drive.level
    /// The amp's knobs.
    var ampGain = Rig(name: "").amp.gain
    var ampBass = Rig(name: "").amp.bass
    var ampMiddle = Rig(name: "").amp.middle
    var ampTreble = Rig(name: "").amp.treble
    /// The cabinet, as a ``Rig/Cabinet`` raw value.
    var cabinetValue = Rig(name: "").cabinet.rawValue
    /// The echo's switch and knobs.
    var echoIsOn = Rig(name: "").echo.isOn
    var echoTime = Rig(name: "").echo.time
    var echoFeedback = Rig(name: "").echo.feedback
    var echoMix = Rig(name: "").echo.mix
    /// The room's switch and knobs.
    var roomIsOn = Rig(name: "").room.isOn
    var roomSize = Rig(name: "").room.size
    var roomMix = Rig(name: "").room.mix
    /// The guitar's level into the rig.
    var guitarVolume = Rig(name: "").guitarVolume

    /// `rig` as `person`'s in `slot`.
    init(person: Person, slot: RigSlot, rig: Rig) {
        self.person = person
        slotValue = slot.rawValue
        keep(rig)
    }

    /// The slot; nil for one this build doesn't know.
    var slot: RigSlot? { RigSlot(rawValue: slotValue) }

    /// The rig it keeps. A cabinet this build doesn't know never reaches
    /// here: the open refuses a journal holding one (``Journal/OpenFailure/newer``).
    var rig: Rig {
        var rig = Rig(name: name)
        (rig.gate.isOn, rig.gate.threshold) = (gateIsOn, gateThreshold)
        (rig.drive.isOn, rig.drive.drive) = (driveIsOn, drive)
        (rig.drive.tone, rig.drive.level) = (driveTone, driveLevel)
        (rig.amp.gain, rig.amp.bass) = (ampGain, ampBass)
        (rig.amp.middle, rig.amp.treble) = (ampMiddle, ampTreble)
        rig.cabinet = Rig.Cabinet(rawValue: cabinetValue) ?? .open1x12
        (rig.echo.isOn, rig.echo.time) = (echoIsOn, echoTime)
        (rig.echo.feedback, rig.echo.mix) = (echoFeedback, echoMix)
        (rig.room.isOn, rig.room.size, rig.room.mix) = (roomIsOn, roomSize, roomMix)
        rig.guitarVolume = guitarVolume
        return rig
    }

    /// Keeps `rig`'s every setting.
    func keep(_ rig: Rig) {
        name = rig.name
        (gateIsOn, gateThreshold) = (rig.gate.isOn, rig.gate.threshold)
        (driveIsOn, drive) = (rig.drive.isOn, rig.drive.drive)
        (driveTone, driveLevel) = (rig.drive.tone, rig.drive.level)
        (ampGain, ampBass) = (rig.amp.gain, rig.amp.bass)
        (ampMiddle, ampTreble) = (rig.amp.middle, rig.amp.treble)
        cabinetValue = rig.cabinet.rawValue
        (echoIsOn, echoTime) = (rig.echo.isOn, rig.echo.time)
        (echoFeedback, echoMix) = (rig.echo.feedback, rig.echo.mix)
        (roomIsOn, roomSize, roomMix) = (rig.room.isOn, rig.room.size, rig.room.mix)
        guitarVolume = rig.guitarVolume
    }
}
