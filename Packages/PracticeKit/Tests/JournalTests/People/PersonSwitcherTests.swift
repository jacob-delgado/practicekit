import Foundation
import Journal
import Observation
import Synchronization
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
        var whileTaking: (PersonSwitch.Stage) -> Void = { _ in }
        var hold: SessionHold?

        init(_ name: String, log: Log) {
            self.name = name
            self.log = log
        }

        func endSessionForRemoval() {
            hold = nil
            log.entries.append("\(name) ends its session")
        }

        func showSession() {
            log.entries.append("\(name) shows its session")
        }

        func take(_ stage: PersonSwitch.Stage, toward person: Person?) {
            let what =
                switch stage {
                case .stopping: "stops"
                case .saving: "saves"
                case .closing: "closes"
                case .building: "builds for \(person?.name ?? "nobody")"
                }
            log.entries.append("\(name) \(what)")
            whileTaking(stage)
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
        journal = try Journal(storage: .inMemory)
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
    }

    @Test func aPartBuildingReadsTheChosenAsPracticing() throws {
        // Arrange
        let switcher = PersonSwitcher(practicing: alex)
        let part = Part("part", log: log)
        var practicingAsBuilt: Person?
        part.whileTaking = { stage in
            if stage == .building { practicingAsBuilt = switcher.person }
        }
        switcher.join(part)

        // Act
        try switcher.choose(sam)

        // Assert
        #expect(practicingAsBuilt === sam)
    }

    @Test func aChoiceRefusedWhileASessionHoldsWhoIsPracticingTouchesNoPart() throws {
        // Arrange: a session open in the second part of two; each is kept
        // here, as `PersonSwitcher` holds a part weakly
        let switcher = PersonSwitcher(practicing: alex)
        let other = Part("other", log: log)
        let holding = Part("holding", log: log)
        holding.hold = .running
        switcher.join(other)
        switcher.join(holding)
        log.entries.removeAll()

        // Act & Assert
        #expect(throws: PersonSwitch.Refusal.heldBySession) { try switcher.choose(sam) }
        #expect(log.entries.isEmpty)
        #expect(switcher.person === alex)
        #expect(switcher.hold == .running)
    }

    @Test(arguments: [
        PersonSwitch.Stage.stopping, .saving, .closing, .building,
    ])
    func oneSwitchAtATimeAPartChoosingMidSwitchIsRefused(at stage: PersonSwitch.Stage) throws {
        // Arrange: a part that chooses Alex again at `stage` of a switch to Sam
        let switcher = PersonSwitcher(practicing: alex)
        let part = Part("part", log: log)
        var refusal: PersonSwitch.Refusal?
        part.whileTaking = { taken in
            guard taken == stage else { return }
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

    @Test func aSessionRunningAnywhereHoldsWhoIsPracticingAsRunning() {
        // Arrange: one summary showing, one session running
        let switcher = PersonSwitcher(practicing: alex)
        let summary = Part("summary", log: log)
        summary.hold = .summaryShowing
        let running = Part("running", log: log)
        running.hold = .running
        switcher.join(summary)

        // Act
        switcher.join(running)

        // Assert: what's left to do is to stop it first
        #expect(switcher.hold == .running)
    }

    @Test func aSummaryAloneHoldsWhoIsPracticingUntilItCloses() {
        // Arrange
        let switcher = PersonSwitcher(practicing: alex)
        let summary = Part("summary", log: log)
        summary.hold = .summaryShowing

        // Act
        switcher.join(summary)

        // Assert
        #expect(switcher.hold == .summaryShowing)
    }

    @Test func showingTheSessionShowsTheOneThatRuns() {
        // Arrange: no session, a summary, a running session
        let switcher = PersonSwitcher(practicing: alex)
        let idle = Part("idle", log: log)
        let summary = Part("summary", log: log)
        summary.hold = .summaryShowing
        let running = Part("running", log: log)
        running.hold = .running
        for part in [idle, summary, running] { switcher.join(part) }
        log.entries.removeAll()

        // Act
        switcher.showSession()

        // Assert
        #expect(log.entries == ["running shows its session"])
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

    @Test func aPartThatLeavesMidSessionHoldsWhoIsPracticingNoMore() {
        // Arrange: a session running in a part, the hold watched
        let switcher = PersonSwitcher(practicing: alex)
        let holding = Part("holding", log: log)
        holding.hold = .running
        switcher.join(holding)
        let told = Mutex(false)
        withObservationTracking {
            _ = switcher.hold
        } onChange: {
            told.withLock { $0 = true }
        }

        // Act: its window closed
        switcher.leave(holding)

        // Assert: held no more, and whoever watches the hold reads it again
        #expect(switcher.hold == nil)
        #expect(told.withLock { $0 })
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

    @Test func joiningAgainTellsNoOneWatchingTheHold() {
        // Arrange: a part joined, and the hold watched
        let switcher = PersonSwitcher(practicing: alex)
        let part = Part("part", log: log)
        switcher.join(part)
        let told = Mutex(false)
        withObservationTracking {
            _ = switcher.hold
        } onChange: {
            told.withLock { $0 = true }
        }

        // Act
        switcher.join(part)

        // Assert
        #expect(!told.withLock { $0 })
    }

    @Test func leavingWhenNotJoinedTellsNoOneWatchingTheHold() {
        // Arrange
        let switcher = PersonSwitcher(practicing: alex)
        let joined = Part("joined", log: log)
        switcher.join(joined)
        let stranger = Part("stranger", log: log)
        let told = Mutex(false)
        withObservationTracking {
            _ = switcher.hold
        } onChange: {
            told.withLock { $0 = true }
        }

        // Act
        switcher.leave(stranger)

        // Assert
        #expect(!told.withLock { $0 })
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
        first.hold = .running
        second.hold = .summaryShowing
        switcher.join(first)
        switcher.join(second)
        log.entries.removeAll()

        // Act: the sessions end for the removal
        switcher.endSessionsForRemoval()

        // Assert: held no more
        #expect(log.entries == ["first ends its session", "second ends its session"])
        #expect(switcher.hold == nil)

        // Act: someone else chosen
        try switcher.choose(sam)

        // Assert: they practice
        #expect(switcher.person === sam)
    }

}

/// Removing someone hands over from them first.
extension PersonSwitcherTests {
    /// Removing who practices hands over first: every part closes for
    /// them and builds for the next before the removal begins, so no
    /// screen of theirs is still reading as their rows go.
    @Test func aRemovalOfWhoPracticesHandsOverBeforeItBegins() throws {
        // Arrange
        let switcher = PersonSwitcher(practicing: alex)
        let part = Part("part", log: log)
        part.hold = .running
        switcher.join(part)
        log.entries.removeAll()

        // Act
        let removed = switcher.remove(alex, handingOverTo: sam, choosing: choose(on: switcher)) {
            log.entries.append("removal begins, \(switcher.person?.name ?? "nobody") practicing")
        }

        // Assert
        #expect(removed)
        #expect(
            log.entries == [
                "part ends its session", "part stops", "part saves", "part closes",
                "part builds for Sam", "removal begins, Sam practicing",
            ])
    }

    @Test func aRemovalWithNoOneToHandOverToDoesntBegin() {
        // Arrange
        let switcher = PersonSwitcher(practicing: alex)
        let part = Part("part", log: log)
        switcher.join(part)
        log.entries.removeAll()

        // Act
        let removed = switcher.remove(alex, handingOverTo: nil, choosing: choose(on: switcher)) {
            log.entries.append("removal begins")
        }

        // Assert: their session ends, and they stay
        #expect(!removed)
        #expect(log.entries == ["part ends its session"])
        #expect(switcher.person === alex)
    }

    @Test func aRemovalOfSomeoneNotPracticingBeginsAtOnce() {
        // Arrange
        let switcher = PersonSwitcher(practicing: alex)
        let part = Part("part", log: log)
        switcher.join(part)
        log.entries.removeAll()

        // Act
        let removed = switcher.remove(sam, handingOverTo: alex, choosing: choose(on: switcher)) {
            log.entries.append("removal begins")
        }

        // Assert
        #expect(removed)
        #expect(log.entries == ["removal begins"])
        #expect(switcher.person === alex)
    }

    /// Chooses on `switcher` as the app does, a refusal recorded.
    private func choose(on switcher: PersonSwitcher) -> (Person) -> Void {
        { person in
            do {
                try switcher.choose(person)
            } catch {
                Issue.record("Choosing \(person.name) was refused: \(error)")
            }
        }
    }
}
