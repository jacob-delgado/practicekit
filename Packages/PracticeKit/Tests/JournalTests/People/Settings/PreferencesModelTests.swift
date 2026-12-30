import Foundation
@_spi(JournalInvariants) import Journal
import Observation
import PracticeVocabulary
import Synchronization
import Testing

/// The preferences of whoever practices, one model for the app: read as
/// someone is chosen, a change written as its field alone, for the person
/// whose change it was.
@MainActor
struct PreferencesModelTests {
    private let journal: Journal
    private let sam: Person
    private let alex: Person
    private let problems = RecordedProblems()

    init() throws {
        journal = try Journal.inMemory()
        sam = try journal.addPerson(named: "Sam", role: .student)
        alex = try journal.addPerson(named: "Alex", role: .student)
    }

    /// `model` bound to the journal, with `person` practicing.
    private func bound(
        _ model: PreferencesModel = PreferencesModel(), for person: Person
    ) -> PreferencesModel {
        model.bind(to: journal, problems: problems)
        model.take(.building, toward: person)
        return model
    }

    @Test func choosingSomeoneReadsTheirsAndWritesNothing() throws {
        // Arrange
        try journal.updatePreferences(of: sam, at: .now) { $0.showsLooper = true }
        let model = PreferencesModel()
        model.bind(to: journal, problems: problems)

        // Act
        model.take(.building, toward: sam)

        // Assert
        #expect(model.showsLooper)
        #expect(model.canChange)
        #expect(try journal.rowCounts()["PersonPreferences"] == 1)
    }

    @Test func someoneWhoChangedNothingReadsTheDefaultsAndNoRowIsMade() throws {
        // Arrange
        let model = PreferencesModel()
        model.bind(to: journal, problems: problems)

        // Act
        model.take(.building, toward: alex)

        // Assert
        #expect(model.songVolume == Person.Preferences().songVolume)
        #expect(try journal.rowCounts()["PersonPreferences"] == 0)
    }

    @Test func aChangeWritesItsFieldAloneOverWhatAnotherWindowKept() throws {
        // Arrange: the looper shown since the model read
        let model = bound(for: sam)
        try journal.updatePreferences(of: sam, at: .now) { $0.showsLooper = true }

        // Act
        model.set(\.playsStepChime, to: false)

        // Assert
        let kept = try journal.preferences(of: sam)
        #expect(!kept.playsStepChime)
        #expect(kept.showsLooper)
        #expect(!model.playsStepChime)
    }

    @Test func aChoiceIsKeptAtOnce() throws {
        // Arrange
        let model = bound(for: sam)

        // Act
        model.set(\.guitarInput, to: .stereoPair)

        // Assert
        #expect(try journal.preferences(of: sam).guitarInput == .stereoPair)
    }

    @Test func aSliderIsKeptOnceItRestsNotAsItMoves() throws {
        // Arrange
        let model = bound(for: sam)

        // Act: dragged, then saved as Quit would
        model.set(\.songVolume, to: 0.7)
        model.set(\.songVolume, to: 0.5)
        let whileMoving = try journal.preferences(of: sam).songVolume
        model.saveNow()

        // Assert
        #expect(whileMoving == Person.Preferences().songVolume)
        #expect(model.songVolume == 0.5)
        #expect(try journal.preferences(of: sam).songVolume == 0.5)
    }

    /// A slider at rest is kept by itself, with no Quit or switch to save
    /// it, as it was when it came to rest, and not before.
    @Test func aSliderAtRestIsKeptByItself() throws {
        // Arrange
        let rest = HeldRest()
        let model = bound(PreferencesModel(rest: rest), for: sam)
        model.set(\.songVolume, to: 0.7)
        model.set(\.songVolume, to: 0.5)
        let rowsWhileMoving = try journal.rowCounts()["PersonPreferences"]

        // Act
        rest.end()

        // Assert
        #expect(rowsWhileMoving == 0)
        #expect(try journal.preferences(of: sam).songVolume == 0.5)
    }

    /// A slider moved as the journal closes is let go, so its rest ending
    /// after keeps nothing.
    @Test func aRestEndingAfterTheJournalClosedKeepsNothing() throws {
        // Arrange
        let rest = HeldRest()
        let model = bound(PreferencesModel(rest: rest), for: sam)
        model.set(\.songVolume, to: 0.4)
        model.unbind()
        _ = bound(model, for: sam)

        // Act
        rest.end()

        // Assert
        #expect(try journal.rowCounts()["PersonPreferences"] == 0)
    }

    @Test func aSliderMovedBeforeSomeoneElseIsChosenIsKeptForWhoMovedIt() throws {
        // Arrange
        try journal.updatePreferences(of: alex, at: .now) { $0.pitchOfAHertz = 442 }
        let model = bound(for: sam)
        model.set(\.songVolume, to: 0.4)

        // Act
        for stage in [PersonSwitch.Stage.stopping, .saving, .closing, .building] {
            model.take(stage, toward: alex)
        }

        // Assert
        #expect(try journal.preferences(of: sam).songVolume == 0.4)
        #expect(try journal.preferences(of: alex).songVolume == Person.Preferences().songVolume)
        #expect(model.songVolume == Person.Preferences().songVolume)
        #expect(model.pitchOfAHertz == 442)
    }

    @Test func aSliderMovedAsTheJournalClosesIsLetGo() throws {
        // Arrange
        let model = bound(for: sam)
        model.set(\.songVolume, to: 0.4)

        // Act: the journal closed, then opened again
        model.unbind()
        let whileClosed = model.canChange
        let shownWhileClosed = model.songVolume
        _ = bound(model, for: sam)
        model.saveNow()

        // Assert
        #expect(!whileClosed)
        #expect(shownWhileClosed == 0.4)
        #expect(try journal.preferences(of: sam).songVolume == Person.Preferences().songVolume)
    }

    @Test func nothingChangesWhileNoJournalIsBound() throws {
        // Arrange
        let model = bound(for: sam)
        model.unbind()

        // Act
        model.set(\.showsLooper, to: true)

        // Assert
        #expect(!model.showsLooper)
        #expect(try journal.rowCounts()["PersonPreferences"] == 0)
    }

    @Test func aLaunchArgumentOverridesWhatEveryoneKept() throws {
        // Arrange: as a UI test's launch sets it
        try journal.updatePreferences(of: alex, at: .now) { $0.opensOnTuner = true }
        let model = PreferencesModel { $0.opensOnTuner = false }
        let before = model.opensOnTuner

        // Act
        _ = bound(model, for: sam)
        let sams = model.opensOnTuner
        model.take(.building, toward: alex)

        // Assert
        #expect(!before)
        #expect(!sams)
        #expect(!model.opensOnTuner)
        #expect(try journal.preferences(of: alex).opensOnTuner)
    }

    /// A failed read is said, with Try Again, and shows the defaults
    /// meanwhile: never the last person's, for the one chosen.
    @Test func aFailedReadOfSomeoneChosenShowsTheDefaultsNotTheLastPersons() throws {
        // Arrange: Alex at 442 Hz on a stereo pair, practicing
        try journal.updatePreferences(of: alex, at: .now) {
            $0.pitchOfAHertz = 442
            $0.guitarInput = .stereoPair
        }
        let model = bound(for: alex)
        problems.readsFail(for: sam)

        // Act
        model.take(.building, toward: sam)

        // Assert
        #expect(model.pitchOfAHertz == Person.Preferences().pitchOfAHertz)
        #expect(model.guitarInput == Person.Preferences().guitarInput)
        #expect(problems.failures == [.reading(sam.id)])
    }

    /// As Start Over's empty journal opens: no one to read, so the
    /// defaults, through the launch's overrides, and nothing to change.
    @Test func noOneChosenShowsTheDefaultsThroughTheOverrides() throws {
        // Arrange
        try journal.updatePreferences(of: alex, at: .now) {
            $0.pitchOfAHertz = 442
            $0.appearance = .dark
            $0.opensOnTuner = true
        }
        let model = bound(PreferencesModel { $0.opensOnTuner = false }, for: alex)

        // Act
        model.take(.building, toward: nil)

        // Assert
        #expect(model.pitchOfAHertz == Person.Preferences().pitchOfAHertz)
        #expect(model.appearance == Person.Preferences().appearance)
        #expect(!model.opensOnTuner)
        #expect(!model.canChange)
    }

    @Test func anotherJournalBoundShowsTheDefaultsUntilSomeoneIsChosen() throws {
        // Arrange
        try journal.updatePreferences(of: alex, at: .now) { $0.pitchOfAHertz = 442 }
        let model = bound(for: alex)

        // Act
        model.bind(to: try Journal.inMemory(), problems: problems)

        // Assert
        #expect(model.pitchOfAHertz == Person.Preferences().pitchOfAHertz)
        #expect(!model.canChange)
    }

    @Test func aChangeThatFailsIsSaidForItsPerson() throws {
        // Arrange: Sam's removal begun under the model
        let model = bound(for: sam)
        try journal.beginRemoving(sam)

        // Act
        model.set(\.showsBlockKey, to: true)

        // Assert
        #expect(problems.failures == [.saving(sam.id, \Person.Preferences.showsBlockKey)])
    }

    @Test func aChangeRedrawsOnlyWhatReadsItsField() throws {
        // Arrange
        let model = bound(for: sam)
        let looperRedrawn = Mutex(false)
        let volumeRedrawn = Mutex(false)
        withObservationTracking {
            _ = model.showsLooper
        } onChange: {
            looperRedrawn.withLock { $0 = true }
        }
        withObservationTracking {
            _ = model.songVolume
        } onChange: {
            volumeRedrawn.withLock { $0 = true }
        }

        // Act
        model.set(\.songVolume, to: 0.3)

        // Assert
        #expect(volumeRedrawn.withLock { $0 })
        #expect(!looperRedrawn.withLock { $0 })
    }
}

/// What a model said failed, by whose it was.
@MainActor
private final class RecordedProblems: PreferencesProblems {
    enum Failure: Equatable {
        case saving(UUID, PartialKeyPath<Person.Preferences>)
        case reading(UUID)
    }

    private(set) var failures: [Failure] = []
    /// Whose reads fail, as a read that throws does.
    private var failingReads: Set<UUID> = []

    /// Makes every read of `person`'s preferences fail.
    func readsFail(for person: Person) {
        failingReads.insert(person.id)
    }

    func attempt(
        saving field: PartialKeyPath<Person.Preferences>, of person: Person,
        _ write: @escaping @MainActor () throws -> Void
    ) {
        do {
            try write()
        } catch {
            failures.append(.saving(person.id, field))
        }
    }

    func read(
        of person: Person, readAgain: @escaping @MainActor () -> Void,
        _ read: @MainActor () throws -> Person.Preferences
    ) -> Person.Preferences? {
        do {
            guard !failingReads.contains(person.id) else { throw ReadFailed() }
            return try read()
        } catch {
            failures.append(.reading(person.id))
            return nil
        }
    }
}

/// A read that failed, as an unreadable store's does.
private struct ReadFailed: Error {}
