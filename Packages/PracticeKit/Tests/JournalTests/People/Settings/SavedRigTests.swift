import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import SwiftData
import Testing

/// Each person's four rigs, A to D, kept in the journal: the starters
/// until they change one, then all four, each change writing only the
/// settings it changed.
@MainActor
struct SavedRigTests {
    @Test func someoneWhoChangedNoRigPlaysTheStartersAndNothingIsKept() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let rigs = try journal.rigs(of: sam)

        // Assert
        #expect(rigs == Rig.starters)
        #expect(try journal.rowCounts()["SavedRig"] == 0)
    }

    @Test func theFirstChangeKeepsAllFourRigsWithIt() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var crunch = Rig.starters[1]
        crunch.amp.gain = 9
        var edit = RigEdit(of: Rig.starters[1])
        edit.record(crunch)

        // Act
        try journal.updateRig(in: .rigB, of: sam, with: edit)

        // Assert
        var expected = Rig.starters
        expected[1] = crunch
        #expect(try journal.rigs(of: sam) == expected)
        #expect(try journal.rowCounts()["SavedRig"] == 4)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func twoWindowsChangingOneRigEachKeepTheirOwnChange() throws {
        // Arrange: each window's edit begins from the rig as kept
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let clean = try journal.rigs(of: sam)[0]
        var driven = clean
        driven.drive.drive = 9
        var echoed = clean
        echoed.echo.isOn = true
        var first = RigEdit(of: clean)
        first.record(driven)
        var second = RigEdit(of: clean)
        second.record(echoed)

        // Act
        try journal.updateRig(in: .rigA, of: sam, with: first)
        try journal.updateRig(in: .rigA, of: sam, with: second)

        // Assert
        let kept = try journal.rigs(of: sam)[0]
        #expect(kept.drive.drive == 9)
        #expect(kept.echo.isOn)
    }

    @Test func aChangeToOnePersonsRigLeavesTheOthersRigs() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        var lead = Rig.starters[2]
        lead.cabinet = .direct
        var edit = RigEdit(of: Rig.starters[2])
        edit.record(lead)

        // Act
        try journal.updateRig(in: .rigC, of: sam, with: edit)

        // Assert
        #expect(try journal.rigs(of: alex) == Rig.starters)
        #expect(try journal.rigs(of: sam)[2].cabinet == .direct)
    }

    @Test func aRigChangedForSomeoneBeingRemovedIsRefused() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        try journal.beginRemoving(sam)
        var edit = RigEdit(of: Rig.starters[0])
        edit.record(Rig(name: "Mine"))

        // Act & Assert
        #expect(throws: Journal.Failure.personBeingRemoved) {
            try journal.updateRig(in: .rigA, of: sam, with: edit)
        }
    }

    /// The clean rig with every setting changed, each knob to a value
    /// none of the others holds.
    private static var everythingChanged: Rig {
        var rig = Rig.starters[0]
        rig.name = "Everything changed"
        rig.gate.isOn.toggle()
        rig.drive.isOn.toggle()
        rig.echo.isOn.toggle()
        rig.room.isOn.toggle()
        rig.gate.threshold = 0.25
        (rig.drive.drive, rig.drive.tone, rig.drive.level) = (0.5, 0.75, 1.25)
        (rig.amp.gain, rig.amp.bass, rig.amp.middle, rig.amp.treble) = (1.5, 1.75, 2.25, 2.5)
        rig.cabinet = rig.cabinet == .direct ? .closed4x12 : .direct
        (rig.echo.time, rig.echo.feedback, rig.echo.mix) = (2.75, 3.25, 3.5)
        (rig.room.size, rig.room.mix) = (3.75, 4.25)
        rig.guitarVolume = 4.5
        return rig
    }

    /// Each setting is kept in a column of its own and read back from it.
    @Test(arguments: Rig.Setting.allCases)
    func eachSettingIsKeptAndReadBackAsItsOwn(_ setting: Rig.Setting) throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let clean = Rig.starters[0]
        let changed = clean.taking([setting], from: Self.everythingChanged)
        try #require(changed.settings(differingFrom: clean) == [setting])
        var edit = RigEdit(of: clean)
        edit.record(changed)

        // Act
        try journal.updateRig(in: .rigA, of: sam, with: edit)

        // Assert
        #expect(try journal.rigs(of: sam)[0] == changed)
    }

    @Test func someoneMissingARigBreaksTheRuleOfAllFour() throws {
        // Arrange: Sam's rigs kept, and one deleted from another context,
        // which no journal write would do
        let folder = try TemporaryFolder()
        let journal = try Journal(storage: .folder(folder.journal))
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var edit = RigEdit(of: Rig.starters[0])
        edit.record(Rig(name: "Mine"))
        try journal.updateRig(in: .rigA, of: sam, with: edit)
        let other = ModelContext(
            try ModelContainer(
                for: Journal.schema,
                configurations: ModelConfiguration(url: folder.file("journal.store"))))
        let one = try #require(try other.fetch(FetchDescriptor<SavedRig>()).first)
        other.delete(one)
        try other.save()

        // Act
        let violations = try journal.invariantViolations()

        // Assert
        #expect(violations.map(\.rule) == ["rigs SavedRig A to D"])
        #expect(violations.map(\.rows) == [3])
    }
}
