import Foundation
import Library
import Testing

/// Edit › Undo offered by a model for as long as its view shows: nothing
/// once the view has gone, nothing left behind once the model has, and
/// nothing that keeps the window's undo manager alive.
@MainActor
struct UndoOffersTests {
    /// A window's undo manager whose groups close when each event does,
    /// as a click's or a key press's do.
    private static func undoManager() -> UndoManager {
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        return undoManager
    }

    /// Offers `name` on `offers` as one event of `undoManager`.
    private static func offer(
        _ name: String, on offers: UndoOffers, in undoManager: UndoManager,
        undo: @escaping @MainActor () -> Void = {}
    ) {
        undoManager.beginUndoGrouping()
        offers.offer(name, undo: undo)
        undoManager.endUndoGrouping()
    }

    @Test func anOfferWhileTheViewShowsIsUndone() {
        // Arrange
        let undoManager = Self.undoManager()
        let offers = UndoOffers()
        offers.open(on: undoManager)
        var undone = false
        Self.offer("Find Chords", on: offers, in: undoManager) { undone = true }

        // Act
        undoManager.undo()

        // Assert
        #expect(undone)
    }

    /// Work that finishes after its view went, as a draft of chords found
    /// once another song was chosen, offers nothing: there's no song open
    /// to show what Undo would change.
    @Test func anOfferOnceTheViewHasGoneIsNotMade() {
        // Arrange
        let undoManager = Self.undoManager()
        let offers = UndoOffers()
        offers.open(on: undoManager)
        offers.close()
        var undone = false

        // Act
        Self.offer("Find Chords", on: offers, in: undoManager) { undone = true }
        let offered = undoManager.undoActionName
        undoManager.undo()

        // Assert
        #expect(offered.isEmpty)
        #expect(!undone)
    }

    /// The undo manager keeps the model it calls unretained: an offer
    /// left behind would call into one gone, and crash.
    @Test func whatWasOfferedGoesWithTheModel() {
        // Arrange
        let undoManager = Self.undoManager()
        var offers: UndoOffers? = UndoOffers()
        offers?.open(on: undoManager)
        if let offers { Self.offer("Find Chords", on: offers, in: undoManager) }

        // Act
        offers = nil

        // Assert
        #expect(!undoManager.canUndo)
    }

    /// An undo manager holds its offers until they are undone or end, so
    /// one that held its undo manager in turn would never let it go.
    @Test func anOfferDoesNotKeepTheUndoManagerAlive() {
        // Arrange
        let offers = UndoOffers()
        weak var released: UndoManager?
        do {
            let undoManager = Self.undoManager()
            offers.open(on: undoManager)
            Self.offer("Find Chords", on: offers, in: undoManager)
            released = undoManager
        }

        // Act
        let isOpen = offers.isOpen

        // Assert
        #expect(released == nil)
        #expect(isOpen)
    }

    /// Registered while undoing, an offer is the Redo of what was undone.
    @Test func anOfferMadeWhileUndoingIsTheRedo() {
        // Arrange
        let undoManager = Self.undoManager()
        let offers = UndoOffers()
        offers.open(on: undoManager)
        var steps: [Bool] = []
        func offerStep() {
            offers.offer("Find Chords") {
                steps.append(offers.isStepping)
                offerStep()
            }
        }
        undoManager.beginUndoGrouping()
        offerStep()
        undoManager.endUndoGrouping()

        // Act
        undoManager.undo()
        undoManager.redo()

        // Assert
        #expect(steps == [true, true])
        #expect(undoManager.undoActionName == "Find Chords")
    }

    /// Ending, as a change elsewhere does, waits for the event under way:
    /// actions removed while it is open leave an Undo that does nothing.
    @Test func endingWaitsForTheEventUnderWay() async {
        // Arrange
        let undoManager = Self.undoManager()
        let offers = UndoOffers()
        offers.open(on: undoManager)
        Self.offer("Find Chords", on: offers, in: undoManager)

        // Act
        offers.end()
        let offeredDuringTheEvent = undoManager.canUndo
        await Task.yield()

        // Assert
        #expect(offeredDuringTheEvent)
        #expect(!undoManager.canUndo)
    }

    /// An offer made in the event that ended the others stays once they
    /// go.
    @Test func anOfferMadeAsTheOthersEndStays() async {
        // Arrange
        let undoManager = Self.undoManager()
        let offers = UndoOffers()
        offers.open(on: undoManager)
        Self.offer("Rename Chord", on: offers, in: undoManager)

        // Act: one event ends the offers, then offers anew
        undoManager.beginUndoGrouping()
        offers.end()
        offers.offer("Add Chord") {}
        undoManager.endUndoGrouping()
        await Task.yield()

        // Assert
        #expect(undoManager.canUndo)
        #expect(undoManager.undoActionName == "Add Chord")
    }
}
