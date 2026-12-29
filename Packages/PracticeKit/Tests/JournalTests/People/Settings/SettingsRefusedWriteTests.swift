import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// Each write of a person's settings that inserts or deletes a row,
/// refused by the store: undone, and the next write kept. None of these
/// rows is in a list, but a rollback that traps or leaves a row behind
/// shows only on CI's macOS 27.0.x, so each is checked there.
@MainActor
struct SettingsRefusedWriteTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let footswitch = MIDITrigger(kind: .controlChange, channel: 1, number: 64)
    private static let secondSwitch = MIDITrigger(kind: .controlChange, channel: 1, number: 65)
    private static let interface = Person.ChosenSoundDevice(
        uid: "AppleUSBAudioEngine:Maker:Interface:1234:1,2", name: "Interface", modelUID: nil)
    private static let headphones = Person.ChosenSoundDevice(
        uid: "BuiltInHeadphoneOutputDevice", name: "Headphones", modelUID: nil)

    /// A rig named `name`, as `slot`'s starter otherwise.
    private static func edit(_ slot: RigSlot, naming name: String) -> RigEdit {
        var rig = Rig.starters[slot.rawValue]
        var edit = RigEdit(of: rig)
        rig.name = name
        edit.record(rig)
        return edit
    }

    /// A first rig change, refused, inserts none of the four rows.
    @Test func aRigChangeRefusedKeepsNoRowAndTheNextIsKept() throws {
        // Arrange
        let store = RefusingStore()
        let journal = try store.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        store.refusing {
            try journal.updateRig(in: .rigA, of: sam, with: Self.edit(.rigA, naming: "Refused"))
        }

        // Act
        try journal.updateRig(in: .rigB, of: sam, with: Self.edit(.rigB, naming: "Mine"))

        // Assert
        let rigs = try journal.rigs(of: sam)
        #expect(rigs[0] == Rig.starters[0])
        #expect(rigs[1].name == "Mine")
        #expect(try journal.rowCounts()["SavedRig"] == 4)
        #expect(try journal.invariantViolations() == [])
    }

    /// A pedal given another action, refused: its row, deleted and
    /// another inserted, comes back as it was.
    @Test func aPedalReassignedRefusedKeepsItsActionAndTheNextIsKept() throws {
        // Arrange
        let store = RefusingStore()
        let journal = try store.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.assign(Self.footswitch, to: .playPause, for: sam)
        store.refusing { try journal.assign(Self.footswitch, to: .clean, for: sam) }

        // Act
        try journal.assign(Self.secondSwitch, to: .miss, for: sam)

        // Assert
        let pedals = try journal.pedals(of: sam)
        #expect(pedals.action(for: Self.footswitch) == .playPause)
        #expect(pedals.action(for: Self.secondSwitch) == .miss)
        #expect(try journal.rowCounts()["PedalAssignment"] == 2)
        #expect(try journal.invariantViolations() == [])
    }

    /// A device chosen in place of another, refused: the new device's row,
    /// inserted, goes, and the old one's, deleted as no choice named it,
    /// comes back with its choice.
    @Test func aDeviceChosenInsteadRefusedKeepsTheFirstAndTheNextIsKept() throws {
        // Arrange
        let store = RefusingStore()
        let journal = try store.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.chooseSoundDevice(Self.interface, as: .input, of: sam, at: Self.monday)
        store.refusing {
            try journal.chooseSoundDevice(Self.headphones, as: .input, of: sam, at: Self.monday)
        }

        // Act
        try journal.chooseSoundDevice(Self.headphones, as: .output, of: sam, at: Self.monday)

        // Assert
        let preferences = try journal.preferences(of: sam)
        #expect(preferences.inputDevice == Self.interface)
        #expect(preferences.outputDevice == Self.headphones)
        #expect(try journal.rowCounts()["SoundDeviceRecord"] == 2)
        #expect(try journal.invariantViolations() == [])
    }

    /// A first preference, refused, makes no row of preferences.
    @Test func aPreferenceRefusedKeepsNoRowAndTheNextIsKept() throws {
        // Arrange
        let store = RefusingStore()
        let journal = try store.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        store.refusing {
            try journal.updatePreferences(of: sam, at: Self.monday) { $0.showsLooper = true }
        }

        // Act
        try journal.updatePreferences(of: sam, at: Self.monday) { $0.songVolume = 0.5 }

        // Assert
        let preferences = try journal.preferences(of: sam)
        #expect(!preferences.showsLooper)
        #expect(preferences.songVolume == 0.5)
        #expect(try journal.rowCounts()["PersonPreferences"] == 1)
        #expect(try journal.invariantViolations() == [])
    }
}
