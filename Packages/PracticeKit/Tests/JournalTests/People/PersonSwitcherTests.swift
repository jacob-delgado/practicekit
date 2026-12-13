import Foundation
import Journal
import Testing

/// A switch of who's practicing carried out over every part taking part,
/// stage by stage.
@MainActor
struct PersonSwitcherTests {
    /// A part that notes each stage it's asked to do, in a log every part
    /// shares, and can do more as it builds.
    private final class Part: PersonSwitchParticipant {
        let name: String
        let log: Log
        var whileBuilding: () -> Void = {}
        var holdsWhoIsPracticing = false

        init(_ name: String, log: Log) {
            self.name = name
            self.log = log
        }

        func endSessionForRemoval() {
            holdsWhoIsPracticing = false
            log.entries.append("\(name) ends its session")
        }
        func stopForSwitch() { log.entries.append("\(name) stops") }
        func saveForSwitch() { log.entries.append("\(name) saves") }
        func closeForSwitch() { log.entries.append("\(name) closes") }
        func build(for person: Person?) {
            log.entries.append("\(name) builds for \(person?.name ?? "nobody")")
            whileBuilding()
        }
    }

    private final class Log {
        var entries: [String] = []
    }

    private let journal: Journal
    private let alex: Person
    private let sam: Person
    private let log = Log()

    init() throws {
        journal = try Journal(url: nil)
        alex = try journal.addPerson(named: "Alex", role: .student)
        sam = try journal.addPerson(named: "Sam", role: .student)
    }

    @Test func everyPartStopsThenSavesThenClosesThenBuildsForTheChosen() throws {
        // Arrange
        let switcher = PersonSwitcher(practicing: alex)
        let first = Part("first", log: log)
        let second = Part("second", log: log)
        switcher.join(first)
        switcher.join(second)
        log.entries.removeAll()

        // Act
        try switcher.choose(sam)

        // Assert
        #expect(
            log.entries == [
                "first stops", "second stops", "first saves", "second saves", "first closes",
                "second closes", "first builds for Sam", "second builds for Sam",
            ])
        #expect(switcher.person === sam)
        #expect(switcher.state == .idle(practicing: sam.id))
    }

    @Test func aPartBuildingReadsTheChosenAsPracticing() throws {
        // Arrange
        let switcher = PersonSwitcher(practicing: alex)
        let part = Part("part", log: log)
        var practicingAsBuilt: Person?
        part.whileBuilding = { practicingAsBuilt = switcher.person }
        switcher.join(part)

        // Act
        try switcher.choose(sam)

        // Assert
        #expect(practicingAsBuilt === sam)
    }

    @Test func aChoiceRefusedWhileASessionIsOpenTouchesNoPart() throws {
        // Arrange: a session open in one part of two
        let switcher = PersonSwitcher(practicing: alex)
        let holding = Part("holding", log: log)
        holding.holdsWhoIsPracticing = true
        switcher.join(Part("other", log: log))
        switcher.join(holding)
        log.entries.removeAll()

        // Act & Assert
        #expect(throws: PersonSwitch.Refusal.sessionOpen) { try switcher.choose(sam) }
        #expect(log.entries.isEmpty)
        #expect(switcher.person === alex)
        #expect(switcher.isHeld)
    }

    @Test func oneSwitchAtATimeAPartChoosingMidSwitchIsRefused() throws {
        // Arrange: a part that chooses Alex again as it builds for Sam
        let switcher = PersonSwitcher(practicing: alex)
        let part = Part("part", log: log)
        var refusal: PersonSwitch.Refusal?
        part.whileBuilding = {
            do throws(PersonSwitch.Refusal) {
                try switcher.choose(self.alex)
            } catch {
                refusal = error
            }
        }
        switcher.join(part)
        log.entries.removeAll()

        // Act
        try switcher.choose(sam)

        // Assert
        #expect(refusal == .switchUnderWay)
        #expect(switcher.person === sam)
        #expect(log.entries.filter { $0.hasSuffix("stops") }.count == 1)
    }

    @Test func aPartThatLeftTakesNoPart() throws {
        // Arrange
        let switcher = PersonSwitcher(practicing: alex)
        let part = Part("part", log: log)
        switcher.join(part)
        switcher.leave(part)
        log.entries.removeAll()

        // Act
        try switcher.choose(sam)

        // Assert
        #expect(log.entries.isEmpty)
    }

    @Test func aPartThatHasGoneTakesNoPart() throws {
        // Arrange: a part joined, then gone without leaving
        let switcher = PersonSwitcher(practicing: alex)
        var part: Part? = Part("part", log: log)
        if let part { switcher.join(part) }
        part = nil
        log.entries.removeAll()

        // Act
        try switcher.choose(sam)

        // Assert
        #expect(log.entries.isEmpty)
    }

    @Test func aPartJoiningTwiceTakesPartOnce() throws {
        // Arrange
        let switcher = PersonSwitcher(practicing: alex)
        let part = Part("part", log: log)
        switcher.join(part)
        switcher.join(part)

        // Act
        try switcher.choose(sam)

        // Assert
        #expect(log.entries.filter { $0.hasSuffix("stops") } == ["part stops"])
        #expect(
            log.entries.filter { $0.contains("builds") } == [
                "part builds for Alex", "part builds for Sam",
            ])
    }

    @Test func aPartJoiningIsBuiltForWhoeverPractices() {
        // Arrange
        let switcher = PersonSwitcher(practicing: alex)

        // Act
        switcher.join(Part("part", log: log))

        // Assert
        #expect(log.entries == ["part builds for Alex"])
    }

    @Test func aRemovalEndsEverySessionAndHoldsWhoIsPracticingNoMore() throws {
        // Arrange
        let switcher = PersonSwitcher(practicing: alex)
        let first = Part("first", log: log)
        let second = Part("second", log: log)
        first.holdsWhoIsPracticing = true
        second.holdsWhoIsPracticing = true
        switcher.join(first)
        switcher.join(second)
        log.entries.removeAll()

        // Act
        switcher.endSessionsForRemoval()

        // Assert
        #expect(log.entries == ["first ends its session", "second ends its session"])
        #expect(!switcher.isHeld)
        try switcher.choose(sam)
        #expect(switcher.person === sam)
    }
}
