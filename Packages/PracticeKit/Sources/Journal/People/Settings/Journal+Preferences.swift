import Foundation
import SwiftData

extension Journal {
    /// How `person` set the app up: the defaults until they change one.
    public func preferences(of person: Person) throws -> Person.Preferences {
        try preferencesRow(of: person)?.preferences ?? Person.Preferences()
    }

    /// Changes `person`'s preferences as `change` does to them as they
    /// are kept now, changed at `date`: a change of one field leaves every
    /// other as the row holds it, so two windows changing two fields keep
    /// both. Their first change makes their row from the defaults. Throws
    /// ``Failure/personBeingRemoved`` for someone being removed.
    public func updatePreferences(
        of person: Person, at date: Date, _ change: (inout Person.Preferences) -> Void
    ) throws {
        try write {
            try refuseChanges(of: person)
            if let row = try preferencesRow(of: person) {
                var preferences = row.preferences
                change(&preferences)
                row.keep(preferences, at: date)
            } else {
                var preferences = Person.Preferences()
                change(&preferences)
                context.insert(
                    PersonPreferences(person: person, preferences: preferences, at: date))
            }
        }
    }

    /// Makes `device` the sound device `person` uses as `role`, or the
    /// Mac's own for nil, at `date`. The device is kept by its UID, one
    /// row for everyone who chose it, named as `device` names it now; a
    /// device no choice names any longer is forgotten in the same write.
    /// Throws ``Failure/personBeingRemoved`` for someone being removed.
    public func chooseSoundDevice(
        _ device: Person.ChosenSoundDevice?, as role: Person.SoundDeviceRole, of person: Person,
        at date: Date
    ) throws {
        try write {
            try refuseChanges(of: person)
            // Every fetch before the inserts: on macOS 27.0.x a fetch that
            // returns a row drops its links to the write's own inserts.
            let row = try preferencesRow(of: person)
            let found = try device.flatMap { try soundDevice(withUID: $0.uid) }
            let left = row?.device(as: role)
            let namesOfLeft = try left.map { try choicesNaming($0) } ?? 0
            let chosen = device.map { keep($0, found: found) }
            let kept: PersonPreferences
            if let row {
                kept = row
            } else if chosen != nil {
                kept = PersonPreferences(
                    person: person, preferences: Person.Preferences(), at: date)
                context.insert(kept)
            } else {
                return
            }
            kept.choose(chosen, as: role, at: date)
            // Its count held this choice: one more would name it still.
            if let left, left !== chosen, namesOfLeft <= 1 { context.delete(left) }
        }
    }

    /// Deletes every sound device no choice names, as a removal leaves
    /// one only the person removed chose. Changes without saving.
    func forgetSoundDevicesNoOneChose() throws {
        for device in try context.fetch(FetchDescriptor<SoundDeviceRecord>())
        where try choicesNaming(device) == 0 {
            context.delete(device)
        }
    }

    /// How many choices name `device`, each link of each row once, read
    /// through every one-way link to a device.
    func choicesNaming(_ device: SoundDeviceRecord) throws -> Int {
        try Self.choicesNaming([device.persistentModelID], in: context)
    }

    /// How many choices name a device among `devices`, in `context`.
    static func choicesNaming(
        _ devices: [PersistentIdentifier], in context: ModelContext
    ) throws -> Int {
        try oneWayLinks.filter { $0.parent == "SoundDeviceRecord" }
            .reduce(0) { $0 + (try $1.rowsNaming(context, devices)) }
    }

    /// The row of `device`, `found` by its UID or inserted, named as
    /// `device` names it now.
    private func keep(
        _ device: Person.ChosenSoundDevice, found: SoundDeviceRecord?
    ) -> SoundDeviceRecord {
        let record = found ?? SoundDeviceRecord(device)
        if found == nil { context.insert(record) }
        record.keepName(of: device)
        return record
    }

    private func preferencesRow(of person: Person) throws -> PersonPreferences? {
        let id = person.persistentModelID
        var descriptor = FetchDescriptor<PersonPreferences>(
            predicate: #Predicate { $0.person.persistentModelID == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    private func soundDevice(withUID uid: String) throws -> SoundDeviceRecord? {
        var descriptor = FetchDescriptor<SoundDeviceRecord>(predicate: #Predicate { $0.uid == uid })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}

extension PersonPreferences {
    /// The device chosen as `role`; nil for the Mac's own.
    func device(as role: Person.SoundDeviceRole) -> SoundDeviceRecord? {
        switch role {
        case .input: inputDevice
        case .output: outputDevice
        }
    }

    /// Makes `device` the one chosen as `role`, at `date`.
    func choose(_ device: SoundDeviceRecord?, as role: Person.SoundDeviceRole, at date: Date) {
        changedAt = date
        switch role {
        case .input: inputDevice = device
        case .output: outputDevice = device
        }
    }
}
