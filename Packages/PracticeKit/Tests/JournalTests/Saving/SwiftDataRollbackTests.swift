import Foundation
import SwiftData
import Testing

/// A shelf and its books, each book's shelf required: the shape of the
/// journal's parents and their child rows.
@Model
final class RollbackShelf {
    var name: String
    @Relationship(deleteRule: .cascade, inverse: \RollbackBook.shelf)
    var books: [RollbackBook]? = []

    init(name: String) { self.name = name }

    /// Its books' numbers, as held in hand.
    var numbers: [Int] { (books ?? []).map(\.number).sorted() }
}

/// A book on a ``RollbackShelf``.
@Model
final class RollbackBook {
    var number: Int = 0
    var shelf: RollbackShelf

    init(number: Int, shelf: RollbackShelf) {
        self.number = number
        self.shelf = shelf
    }
}

/// A lock whose keys require it: its delete leaves them with none, a
/// save the store refuses as invalid.
@Model
final class RollbackLock {
    var name: String
    @Relationship(deleteRule: .nullify, inverse: \RollbackKey.lock)
    var keys: [RollbackKey]? = []

    init(name: String) { self.name = name }
}

/// A key of a ``RollbackLock``.
@Model
final class RollbackKey {
    var lock: RollbackLock

    init(lock: RollbackLock) { self.lock = lock }
}

/// A writing context, autosave off as the journal's is, holding a saved
/// shelf of books and a saved lock with its key.
@MainActor
struct RollbackLab {
    let container: ModelContainer
    let context: ModelContext
    let shelf: RollbackShelf

    init(books: [Int]) throws {
        container = try ModelContainer(
            for: RollbackShelf.self, RollbackBook.self, RollbackLock.self, RollbackKey.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        context = ModelContext(container)
        context.autosaveEnabled = false
        shelf = RollbackShelf(name: "shelf")
        context.insert(shelf)
        for number in books { context.insert(RollbackBook(number: number, shelf: shelf)) }
        let lock = RollbackLock(name: "lock")
        context.insert(lock)
        context.insert(RollbackKey(lock: lock))
        try context.save()
    }

    /// The book numbered `number` on the shelf.
    func book(_ number: Int) throws -> RollbackBook {
        try #require(shelf.books?.first { $0.number == number })
    }

    /// Deletes the lock and saves: the error the store refused it with.
    @discardableResult
    func saveRefused() throws -> any Error {
        context.delete(try #require(try context.fetch(FetchDescriptor<RollbackLock>()).first))
        return try #require(throws: (any Error).self) { try context.save() }
    }

    /// Fetches the shelf by its identifier, as the journal's rollback
    /// fetches a parent.
    func fetchShelf() throws {
        let id = shelf.persistentModelID
        var descriptor = FetchDescriptor<RollbackShelf>(
            predicate: #Predicate { $0.persistentModelID == id })
        descriptor.fetchLimit = 1
        #expect(try context.fetch(descriptor).first === shelf)
    }

    /// The books' numbers a fresh context reads from the store.
    func stored() throws -> [Int] {
        try ModelContext(container).fetch(FetchDescriptor<RollbackBook>()).map(\.number).sorted()
    }

    /// Whether what the write left pending leads to the shelf, as the
    /// journal's rollback finds a parent: a book inserted or deleted on
    /// it, or the shelf among the changed or deleted models.
    var pendingLeadsToTheShelf: Bool {
        let books = (context.insertedModelsArray + context.deletedModelsArray)
            .compactMap { $0 as? RollbackBook }
        return books.contains { $0.shelf === shelf }
            || (context.changedModelsArray + context.deletedModelsArray).contains { $0 === shelf }
    }
}

/// A write the rollback undoes, which inserted book 3 on the shelf.
enum UndoneWrite: CaseIterable, Sendable {
    /// Its own work threw: nothing processed, no save tried.
    case insertThenThrow
    /// Book 3 deleted again before the write's work threw.
    case insertAndDeleteThenThrow
    /// Book 3 on an empty shelf, the shelf deleted and book 3 with it,
    /// then the save refused: no saved book leads to the shelf.
    case insertThenDeleteTheShelfThenRefused

    /// The books stored before the write.
    var booksBefore: [Int] {
        switch self {
        case .insertThenThrow, .insertAndDeleteThenThrow: [1, 2]
        case .insertThenDeleteTheShelfThenRefused: []
        }
    }

    /// Makes the write in `lab`, up to its rollback.
    @MainActor
    func make(in lab: RollbackLab) throws {
        let book = RollbackBook(number: 3, shelf: lab.shelf)
        lab.context.insert(book)
        switch self {
        case .insertThenThrow: break
        case .insertAndDeleteThenThrow: lab.context.delete(book)
        case .insertThenDeleteTheShelfThenRefused:
            lab.context.delete(lab.shelf)
            try lab.saveRefused()
        }
    }
}

/// What the journal's rollback (`rollBack()`) asks of SwiftData, in a
/// store of its own: the error a save refused as invalid throws, the
/// write's rows still pending once it is refused, a row inserted and
/// deleted in the write pending only as its parent's change, what a
/// write whose own work threw leaves pending, and a fetch of the parent
/// leaving its books as stored. On macOS 27.0.x the
/// rollback alone leaves the parent's books wrong in hand; the fetch
/// mends them.
@MainActor
struct SwiftDataRollbackTests {
    @Test func aSaveThatLeavesARequiredLinkEmptyIsRefusedAsInvalid() throws {
        // Arrange
        let lab = try RollbackLab(books: [1])

        // Act
        let refusal = try lab.saveRefused()

        // Assert
        #expect(SwiftDataError.modelValidationFailure ~= refusal)
    }

    @Test func anInsertTheStoreRefusedIsPendingUntilTheRollback() throws {
        // Arrange
        let lab = try RollbackLab(books: [1])
        let book = RollbackBook(number: 2, shelf: lab.shelf)
        lab.context.insert(book)

        // Act
        try lab.saveRefused()

        // Assert
        #expect(lab.context.insertedModelsArray.contains { $0 === book })
    }

    @Test func aParentFetchedAfterARefusedInsertHoldsItsBooksAsStored() throws {
        // Arrange
        let lab = try RollbackLab(books: [1])
        lab.context.insert(RollbackBook(number: 2, shelf: lab.shelf))
        try lab.saveRefused()

        // Act
        lab.context.rollback()
        try lab.fetchShelf()

        // Assert
        #expect(lab.shelf.numbers == [1])
        #expect(try lab.stored() == [1])
    }

    @Test func aDeleteTheStoreRefusedIsPendingUntilTheRollback() throws {
        // Arrange
        let lab = try RollbackLab(books: [1, 2])
        let book = try lab.book(2)
        lab.context.delete(book)

        // Act
        try lab.saveRefused()

        // Assert
        #expect(lab.context.deletedModelsArray.contains { $0 === book })
    }

    @Test func aParentFetchedAfterARefusedDeleteHoldsItsBooksAsStored() throws {
        // Arrange
        let lab = try RollbackLab(books: [1, 2])
        lab.context.delete(try lab.book(2))
        try lab.saveRefused()

        // Act
        lab.context.rollback()
        try lab.fetchShelf()
        lab.shelf.name = "renamed"
        try lab.context.save()

        // Assert
        #expect(lab.shelf.numbers == [1, 2])
        #expect(try lab.stored() == [1, 2])
    }

    @Test func aRowInsertedAndDeletedBeforeARefusedSaveIsPendingAsItsParentsChange() throws {
        // Arrange
        let lab = try RollbackLab(books: [1, 2])
        let book = RollbackBook(number: 3, shelf: lab.shelf)
        lab.context.insert(book)
        lab.context.delete(book)

        // Act
        try lab.saveRefused()

        // Assert
        #expect(!lab.context.insertedModelsArray.contains { $0 === book })
        #expect(!lab.context.deletedModelsArray.contains { $0 === book })
        #expect(lab.context.changedModelsArray.contains { $0 === lab.shelf })
    }

    @Test func aParentFetchedAfterARowInsertedAndDeletedHoldsItsBooksAsStored() throws {
        // Arrange: book 3 inserted and deleted, then the save refused
        let lab = try RollbackLab(books: [1, 2])
        let book = RollbackBook(number: 3, shelf: lab.shelf)
        lab.context.insert(book)
        lab.context.delete(book)
        try lab.saveRefused()

        // Act
        lab.context.rollback()
        try lab.fetchShelf()
        lab.shelf.name = "renamed"
        try lab.context.save()

        // Assert
        #expect(lab.shelf.numbers == [1, 2])
        #expect(try lab.stored() == [1, 2])
    }

    @Test(arguments: UndoneWrite.allCases)
    func whatAnUndoneWriteLeavesPendingLeadsToItsShelf(_ write: UndoneWrite) throws {
        // Arrange
        let lab = try RollbackLab(books: write.booksBefore)

        // Act
        try write.make(in: lab)

        // Assert
        #expect(lab.pendingLeadsToTheShelf)
    }

    @Test(arguments: UndoneWrite.allCases)
    func theShelfFetchedAfterAnUndoneWriteHoldsItsBooksAsStored(_ write: UndoneWrite) throws {
        // Arrange
        let lab = try RollbackLab(books: write.booksBefore)
        try write.make(in: lab)

        // Act
        lab.context.rollback()
        try lab.fetchShelf()
        lab.shelf.name = "renamed"
        try lab.context.save()

        // Assert
        #expect(lab.shelf.numbers == write.booksBefore)
        #expect(try lab.stored() == write.booksBefore)
    }
}
