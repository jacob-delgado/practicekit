import Foundation
import SwiftData

/// A sound device of this Mac's that someone chose, by Core Audio's UID:
/// the Mac's record, as a person is, named as it was when last chosen so
/// the app can say it while it isn't connected. Kept only while a choice
/// names it (`docs/data-model.md`, *SoundDeviceRecord*).
@Model
final class SoundDeviceRecord {
    /// The identity.
    var id = UUID()
    /// Core Audio's UID for the device.
    var uid = ""
    /// Its name, as Core Audio said it when last chosen.
    var name = ""
    /// Core Audio's model UID, where it has one.
    var modelUID: String?

    /// The device `chosen`.
    init(_ chosen: Person.ChosenSoundDevice) {
        uid = chosen.uid
        keepName(of: chosen)
    }

    /// The device as a choice reads it.
    var chosen: Person.ChosenSoundDevice {
        Person.ChosenSoundDevice(uid: uid, name: name, modelUID: modelUID)
    }

    /// Keeps the name and model `chosen` has now.
    func keepName(of chosen: Person.ChosenSoundDevice) {
        name = chosen.name
        modelUID = chosen.modelUID
    }
}
