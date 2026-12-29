import Foundation
import Journal
import PracticeVocabulary
import Testing

/// A person's rig changes, waiting to be kept: once the knob rests, or at
/// once as someone else is about to practice, the window goes or the app
/// quits, each as theirs who made it, writing only the settings changed.
@MainActor
struct WaitingRigEditsTests {
    /// Each save tried, its rig and whose, and those that failed.
    @MainActor
    private final class Attempts {
        private(set) var tried: [Tried] = []
        private(set) var failed: [Tried] = []
        private let (saves, saved) = AsyncStream.makeStream(of: Tried.self)

        struct Tried: Equatable {
            let slot: RigSlot
            let person: UUID
        }

        /// Runs `write`, recording it, and its failure if it fails.
        func attempt(_ slot: RigSlot, _ person: Person, _ write: () throws -> Void) {
            let tried = Tried(slot: slot, person: person.id)
            self.tried.append(tried)
            do {
                try write()
            } catch {
                failed.append(tried)
            }
            saved.yield(tried)
        }

        /// Waits for the first save tried.
        func firstSave() async -> Tried? {
            for await tried in saves { return tried }
            return nil
        }
    }

    private let journal: Journal
    private let sam: Person
    private let alex: Person
    private let attempts = Attempts()

    init() throws {
        journal = try Journal.inMemory()
        sam = try journal.addPerson(named: "Sam", role: .student)
        alex = try journal.addPerson(named: "Alex", role: .student)
    }

    /// Changes kept `restingTime` after the last, an hour by default, so
    /// the knob never rests within a test and only
    /// ``WaitingRigEdits/saveNow()`` keeps them.
    private func waitingEdits(restingTime: Duration = .seconds(3600)) -> WaitingRigEdits {
        let attempts = attempts
        return WaitingRigEdits(journal: journal, restingTime: restingTime) { slot, person, write in
            attempts.attempt(slot, person, write)
        }
    }

    /// The clean rig, A, with Drive on.
    private static var cleanDriven: Rig {
        var rig = Rig.starters[0]
        rig.drive.isOn = true
        return rig
    }

    // A limit counts from the target's start, so it allows for the whole
    // run (Packages/PracticeKit/CLAUDE.md, *Tests*).
    @Test(.timeLimit(.minutes(10)))
    func aChangeIsKeptOnceTheKnobRests() async throws {
        // Arrange
        let waiting = waitingEdits(restingTime: .milliseconds(1))

        // Act
        waiting.record(Self.cleanDriven, changedFrom: Rig.starters[0], in: .rigA, of: sam)

        // Assert
        let saved = await attempts.firstSave()
        #expect(saved == .init(slot: .rigA, person: sam.id))
        #expect(try journal.rigs(of: sam)[0] == Self.cleanDriven)
    }

    /// Turning a knob writes once, as its last turn left it.
    @Test func aKnobTurnedOverAndOverIsKeptOnce() throws {
        // Arrange
        let waiting = waitingEdits()
        var turned = Rig.starters[0]
        for gain in [4.0, 5, 6] {
            let before = turned
            turned.amp.gain = gain
            waiting.record(turned, changedFrom: before, in: .rigA, of: sam)
        }

        // Act
        waiting.saveNow()

        // Assert
        #expect(attempts.tried == [.init(slot: .rigA, person: sam.id)])
        #expect(try journal.rigs(of: sam)[0].amp.gain == 6)
    }

    /// Only the settings changed here are written, so a change another
    /// window kept meanwhile to the same rig stays.
    @Test func aChangeAnotherWindowKeptMeanwhileStays() throws {
        // Arrange: Drive on here, the bass turned up in another window
        let waiting = waitingEdits()
        waiting.record(Self.cleanDriven, changedFrom: Rig.starters[0], in: .rigA, of: sam)
        var boosted = Rig.starters[0]
        boosted.amp.bass = 8
        var elsewhere = RigEdit(of: Rig.starters[0])
        elsewhere.record(boosted)
        try journal.updateRig(in: .rigA, of: sam, with: elsewhere)

        // Act
        waiting.saveNow()

        // Assert
        let kept = try journal.rigs(of: sam)[0]
        #expect(kept.drive.isOn)
        #expect(kept.amp.bass == 8)
    }

    /// Every rig changed is kept, as the window goes or the app quits.
    @Test func saveNowKeepsEveryRigStillWaiting() throws {
        // Arrange
        let waiting = waitingEdits()
        var echoed = Rig.starters[2]
        echoed.echo.isOn = true
        waiting.record(echoed, changedFrom: Rig.starters[2], in: .rigC, of: sam)
        waiting.record(Self.cleanDriven, changedFrom: Rig.starters[0], in: .rigA, of: sam)

        // Act
        waiting.saveNow()

        // Assert
        #expect(
            attempts.tried == [
                .init(slot: .rigA, person: sam.id), .init(slot: .rigC, person: sam.id),
            ])
        let kept = try journal.rigs(of: sam)
        #expect(kept[0] == Self.cleanDriven)
        #expect(kept[2] == echoed)
    }

    /// A change still waiting stays theirs who made it: someone else's
    /// first change keeps it, as the person's.
    @Test func aChangeOfSomeoneElsesKeepsTheOneWaitingAsTheirsWhoMadeIt() throws {
        // Arrange
        let waiting = waitingEdits()
        waiting.record(Self.cleanDriven, changedFrom: Rig.starters[0], in: .rigA, of: sam)
        var loud = Rig.starters[0]
        loud.amp.gain = 9

        // Act
        waiting.record(loud, changedFrom: Rig.starters[0], in: .rigA, of: alex)

        // Assert: Sam's kept, as Sam's; Alex's waiting
        #expect(attempts.tried == [.init(slot: .rigA, person: sam.id)])
        #expect(try journal.rigs(of: sam)[0] == Self.cleanDriven)
        #expect(try journal.rigs(of: alex) == Rig.starters)
    }

    /// A save that fails is said as theirs whose rig it is.
    @Test func aSaveThatFailsIsSaidForTheRigAndItsPerson() throws {
        // Arrange
        let waiting = waitingEdits()
        waiting.record(Self.cleanDriven, changedFrom: Rig.starters[0], in: .rigA, of: sam)
        try journal.beginRemoving(sam)

        // Act
        waiting.saveNow()

        // Assert
        #expect(attempts.failed == [.init(slot: .rigA, person: sam.id)])
    }
}
