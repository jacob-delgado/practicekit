import Foundation
import Reports
import Testing

/// This Mac's copy of the reply as written here, over the one written
/// before: read only until it is, or again by Try Again while nothing is
/// written over one that couldn't be read; a change waits its half
/// second, cancelling the keep before it; a keep sets aside first one
/// that couldn't be read, and what's said of a damaged one stays said,
/// and of a newer version's until a keep finds it gone.
struct WrittenHereTests {
    typealias WrittenHere = ReviewModel.WrittenHere
    typealias WrittenKeeping = ReviewModel.WrittenKeeping
    typealias WrittenProblem = ReviewModel.WrittenProblem
    typealias Keep = Task<Void, Never>

    private static let folder = URL(filePath: "/Replies", directoryHint: .isDirectory)
    private static let damaged = folder.appending(path: "Sam.written.damaged.json")
    /// One written before that the read found damaged.
    private static let damagedOne = WrittenHere.Before.damaged(keptAs: damaged)
    /// The keep waiting in a state.
    private static let waited = Keep {}
    /// The keep of a change made in a test.
    private static let next = Keep {}

    /// Every state, a keep waiting where one does, and each `over:` every
    /// kind of one before: a state of every case, which
    /// `everyKindHasAState` checks. Each table below has a row for each,
    /// in this order, which `eachTableHasARowForEveryStateInTurn` checks:
    /// a state added here, or a kind of one before, names every table
    /// still missing its row.
    private static let states: [WrittenHere] = [
        .notReadYet, .unreadable, .waitingOverUnreadable(keep: waited), .notKeptOverUnreadable,
        .kept(over: .nothingToSay), .kept(over: damagedOne), .kept(over: .newerVersion),
        .waiting(keep: waited, over: .nothingToSay), .waiting(keep: waited, over: damagedOne),
        .waiting(keep: waited, over: .newerVersion), .notKept(over: .nothingToSay),
        .notKept(over: damagedOne), .notKept(over: .newerVersion),
    ]

    /// Whether a read concerns each: only one not read yet, or one
    /// unreadable with nothing written over it, which Try Again reads
    /// again.
    private static let takesARead: [(WrittenHere, Bool)] = [
        (.notReadYet, true),
        (.unreadable, true),
        (.waitingOverUnreadable(keep: waited), false),
        (.notKeptOverUnreadable, false),
        (.kept(over: .nothingToSay), false),
        (.kept(over: damagedOne), false),
        (.kept(over: .newerVersion), false),
        (.waiting(keep: waited, over: .nothingToSay), false),
        (.waiting(keep: waited, over: damagedOne), false),
        (.waiting(keep: waited, over: .newerVersion), false),
        (.notKept(over: .nothingToSay), false),
        (.notKept(over: damagedOne), false),
        (.notKept(over: .newerVersion), false),
    ]

    /// What a change makes of each.
    private static let changes: [(WrittenHere, WrittenHere)] = [
        (.notReadYet, .waiting(keep: next, over: .nothingToSay)),
        (.unreadable, .waitingOverUnreadable(keep: next)),
        (.waitingOverUnreadable(keep: waited), .waitingOverUnreadable(keep: next)),
        (.notKeptOverUnreadable, .waitingOverUnreadable(keep: next)),
        (.kept(over: .nothingToSay), .waiting(keep: next, over: .nothingToSay)),
        (.kept(over: damagedOne), .waiting(keep: next, over: damagedOne)),
        (.kept(over: .newerVersion), .waiting(keep: next, over: .newerVersion)),
        (.waiting(keep: waited, over: .nothingToSay), .waiting(keep: next, over: .nothingToSay)),
        (.waiting(keep: waited, over: damagedOne), .waiting(keep: next, over: damagedOne)),
        (.waiting(keep: waited, over: .newerVersion), .waiting(keep: next, over: .newerVersion)),
        (.notKept(over: .nothingToSay), .waiting(keep: next, over: .nothingToSay)),
        (.notKept(over: damagedOne), .waiting(keep: next, over: damagedOne)),
        (.notKept(over: .newerVersion), .waiting(keep: next, over: .newerVersion)),
    ]

    /// What a keep that worked makes of each: one written before by a
    /// newer version was gone, as the keep found.
    private static let keepsWorking: [(WrittenHere, WrittenHere)] = [
        (.notReadYet, .kept(over: .nothingToSay)),
        (.unreadable, .kept(over: .nothingToSay)),
        (.waitingOverUnreadable(keep: waited), .kept(over: .nothingToSay)),
        (.notKeptOverUnreadable, .kept(over: .nothingToSay)),
        (.kept(over: .nothingToSay), .kept(over: .nothingToSay)),
        (.kept(over: damagedOne), .kept(over: damagedOne)),
        (.kept(over: .newerVersion), .kept(over: .nothingToSay)),
        (.waiting(keep: waited, over: .nothingToSay), .kept(over: .nothingToSay)),
        (.waiting(keep: waited, over: damagedOne), .kept(over: damagedOne)),
        (.waiting(keep: waited, over: .newerVersion), .kept(over: .nothingToSay)),
        (.notKept(over: .nothingToSay), .kept(over: .nothingToSay)),
        (.notKept(over: damagedOne), .kept(over: damagedOne)),
        (.notKept(over: .newerVersion), .kept(over: .nothingToSay)),
    ]

    /// What a keep that failed after its read makes of each: one written
    /// before by a newer version was gone, as the keep found.
    private static let keepsFailing: [(WrittenHere, WrittenHere)] = [
        (.notReadYet, .notKept(over: .nothingToSay)),
        (.unreadable, .notKeptOverUnreadable),
        (.waitingOverUnreadable(keep: waited), .notKeptOverUnreadable),
        (.notKeptOverUnreadable, .notKeptOverUnreadable),
        (.kept(over: .nothingToSay), .notKept(over: .nothingToSay)),
        (.kept(over: damagedOne), .notKept(over: damagedOne)),
        (.kept(over: .newerVersion), .notKept(over: .nothingToSay)),
        (.waiting(keep: waited, over: .nothingToSay), .notKept(over: .nothingToSay)),
        (.waiting(keep: waited, over: damagedOne), .notKept(over: damagedOne)),
        (.waiting(keep: waited, over: .newerVersion), .notKept(over: .nothingToSay)),
        (.notKept(over: .nothingToSay), .notKept(over: .nothingToSay)),
        (.notKept(over: damagedOne), .notKept(over: damagedOne)),
        (.notKept(over: .newerVersion), .notKept(over: .nothingToSay)),
    ]

    /// What a keep that found the one before unreadable makes of each: set
    /// aside first next time, unless read as a newer version's, never
    /// moved.
    private static let unreadablesFound: [(WrittenHere, WrittenHere)] = [
        (.notReadYet, .notKeptOverUnreadable),
        (.unreadable, .notKeptOverUnreadable),
        (.waitingOverUnreadable(keep: waited), .notKeptOverUnreadable),
        (.notKeptOverUnreadable, .notKeptOverUnreadable),
        (.kept(over: .nothingToSay), .notKeptOverUnreadable),
        (.kept(over: damagedOne), .notKeptOverUnreadable),
        (.kept(over: .newerVersion), .notKept(over: .newerVersion)),
        (.waiting(keep: waited, over: .nothingToSay), .notKeptOverUnreadable),
        (.waiting(keep: waited, over: damagedOne), .notKeptOverUnreadable),
        (.waiting(keep: waited, over: .newerVersion), .notKept(over: .newerVersion)),
        (.notKept(over: .nothingToSay), .notKeptOverUnreadable),
        (.notKept(over: damagedOne), .notKeptOverUnreadable),
        (.notKept(over: .newerVersion), .notKept(over: .newerVersion)),
    ]

    /// The keep waiting in each, which every event that ends a wait hands
    /// back to be cancelled: a change replaces it, and a keep that worked,
    /// failed, or found the one before a newer version's or unreadable,
    /// ends it.
    private static let keepsWaiting: [(WrittenHere, Keep?)] = [
        (.notReadYet, nil),
        (.unreadable, nil),
        (.waitingOverUnreadable(keep: waited), waited),
        (.notKeptOverUnreadable, nil),
        (.kept(over: .nothingToSay), nil),
        (.kept(over: damagedOne), nil),
        (.kept(over: .newerVersion), nil),
        (.waiting(keep: waited, over: .nothingToSay), waited),
        (.waiting(keep: waited, over: damagedOne), waited),
        (.waiting(keep: waited, over: .newerVersion), waited),
        (.notKept(over: .nothingToSay), nil),
        (.notKept(over: damagedOne), nil),
        (.notKept(over: .newerVersion), nil),
    ]

    /// What the window says of each: how it is kept, and the one before.
    private static let said: [(WrittenHere, (WrittenKeeping, WrittenProblem?))] = [
        (.notReadYet, (.kept, nil)),
        (.unreadable, (.kept, .notRead)),
        (.waitingOverUnreadable(keep: waited), (.waiting, .notRead)),
        (.notKeptOverUnreadable, (.notKept, .notRead)),
        (.kept(over: .nothingToSay), (.kept, nil)),
        (.kept(over: damagedOne), (.kept, .damaged(keptAs: damaged))),
        (.kept(over: .newerVersion), (.kept, .newerVersion)),
        (.waiting(keep: waited, over: .nothingToSay), (.waiting, nil)),
        (.waiting(keep: waited, over: damagedOne), (.waiting, .damaged(keptAs: damaged))),
        (.waiting(keep: waited, over: .newerVersion), (.waiting, .newerVersion)),
        (.notKept(over: .nothingToSay), (.notKept, nil)),
        (.notKept(over: damagedOne), (.notKept, .damaged(keptAs: damaged))),
        (.notKept(over: .newerVersion), (.notKept, .newerVersion)),
    ]

    /// Whether each sets the one before aside first, and keeps a change
    /// the person didn't make.
    private static let keeps: [(WrittenHere, (setsAsideFirst: Bool, unasked: Bool))] = [
        (.notReadYet, (false, true)),
        (.unreadable, (true, false)),
        (.waitingOverUnreadable(keep: waited), (true, false)),
        (.notKeptOverUnreadable, (true, false)),
        (.kept(over: .nothingToSay), (false, true)),
        (.kept(over: damagedOne), (false, true)),
        (.kept(over: .newerVersion), (false, false)),
        (.waiting(keep: waited, over: .nothingToSay), (false, true)),
        (.waiting(keep: waited, over: damagedOne), (false, true)),
        (.waiting(keep: waited, over: .newerVersion), (false, false)),
        (.notKept(over: .nothingToSay), (false, true)),
        (.notKept(over: damagedOne), (false, true)),
        (.notKept(over: .newerVersion), (false, false)),
    ]

    /// Each table's states, by its name: Swift can't list a type's static
    /// properties, so a table is checked only once it is named here.
    private static let tables: [(String, [WrittenHere])] = [
        ("takesARead", takesARead.map(\.0)), ("changes", changes.map(\.0)),
        ("keepsWorking", keepsWorking.map(\.0)), ("keepsFailing", keepsFailing.map(\.0)),
        ("unreadablesFound", unreadablesFound.map(\.0)),
        ("keepsWaiting", keepsWaiting.map(\.0)), ("said", said.map(\.0)),
        ("keeps", keeps.map(\.0)),
    ]

    /// What each read comes to, from one not read yet or unreadable.
    private static let reads: [(Result<ReplyDraft?, ReplyDrafts.Failure>, WrittenHere)] = [
        (.success(ReplyDraft()), .kept(over: .nothingToSay)),
        (.success(nil), .kept(over: .nothingToSay)),
        (.failure(.unreadable), .unreadable),
        (.failure(.damaged(setAside: "Sam.written.damaged.json")), .kept(over: damagedOne)),
        (.failure(.newerVersion), .kept(over: .newerVersion)),
    ]

    @Test func everyKindHasAState() {
        // Act
        let kinds = Set(Self.states.map(WrittenHereKind.init))

        // Assert
        #expect(kinds == Set(WrittenHereKind.allCases))
    }

    @Test(arguments: tables)
    func eachTableHasARowForEveryStateInTurn(_ table: String, rows: [WrittenHere]) {
        // Act & Assert
        #expect(rows == Self.states, "\(table)")
    }

    @Test(arguments: takesARead)
    func onlyOneNotReadYetOrUnreadableAwaitsARead(_ copy: WrittenHere, awaits: Bool) {
        // Act
        let awaitsRead = copy.awaitsRead

        // Assert
        #expect(awaitsRead == awaits)
    }

    @Test(arguments: takesARead.filter(\.1).map(\.0), reads)
    func oneNotReadYetOrUnreadableWithNothingWrittenIsWhatItsReadFinds(
        _ copy: WrittenHere, read: (Result<ReplyDraft?, ReplyDrafts.Failure>, WrittenHere)
    ) {
        // Arrange
        var copy = copy

        // Act
        let took = copy.read(read.0, in: Self.folder)

        // Assert
        #expect(took)
        #expect(copy == read.1)
    }

    @Test(arguments: takesARead.filter { !$0.1 }.map(\.0))
    func aReadConcernsNoneWithSomethingWrittenOrGoneOnFrom(_ copy: WrittenHere) {
        // Arrange
        var read = copy

        // Act
        let took = read.read(.success(ReplyDraft()), in: Self.folder)

        // Assert
        #expect(!took)
        #expect(read == copy)
    }

    @Test(arguments: zip(changes, keepsWaiting.map(\.1)))
    func aChangeWaitsOverWhatWasThereAndReplacesTheKeepWaiting(
        _ event: (WrittenHere, WrittenHere), waited: Keep?
    ) {
        // Arrange
        var copy = event.0

        // Act
        let replaced = copy.changed(keptBy: Self.next)

        // Assert
        #expect(copy == event.1)
        #expect(copy.keeping == .waiting)
        #expect(replaced == waited)
    }

    @Test(arguments: zip(keepsWorking, keepsWaiting.map(\.1)))
    func aKeepThatWorkedEndsTheWaitAndAnyUnreadableOneBefore(
        _ event: (WrittenHere, WrittenHere), waited: Keep?
    ) {
        // Arrange
        var copy = event.0

        // Act
        let ended = copy.keepSucceeded()

        // Assert
        #expect(copy == event.1)
        #expect(!copy.setsAsideBeforeKeeping)
        #expect(ended == waited)
    }

    @Test(arguments: zip(keepsFailing, keepsWaiting.map(\.1)))
    func aKeepThatFailedEndsTheWaitAndKeepsAnUnreadableOneBeforeInTheWay(
        _ event: (WrittenHere, WrittenHere), waited: Keep?
    ) {
        // Arrange
        var copy = event.0

        // Act
        let ended = copy.keepFailed()

        // Assert
        #expect(copy == event.1)
        #expect(copy.keeping == .notKept)
        #expect(ended == waited)
    }

    @Test(arguments: keepsWaiting)
    func aNewerVersionsOneFoundByAKeepEndsTheWaitAndIsSaidAndNeverKeptOver(
        _ copy: WrittenHere, ended: Keep?
    ) {
        // Arrange
        var copy = copy

        // Act
        let endedKeep = copy.foundANewerVersion()

        // Assert
        #expect(copy == .notKept(over: .newerVersion))
        #expect(!copy.setsAsideBeforeKeeping)
        #expect(endedKeep == ended)
    }

    @Test(arguments: zip(unreadablesFound, keepsWaiting.map(\.1)))
    func anUnreadableOneFoundByAKeepEndsTheWaitAndIsSetAsideFirstUnlessANewerVersions(
        _ event: (WrittenHere, WrittenHere), waited: Keep?
    ) {
        // Arrange
        var copy = event.0

        // Act
        let ended = copy.foundUnreadable()

        // Assert
        #expect(copy == event.1)
        #expect(copy.keeping == .notKept)
        #expect(ended == waited)
    }

    @Test(arguments: said)
    func eachIsSaidAsItIsKeptAndAsTheOneBeforeWasFound(
        _ copy: WrittenHere, said: (WrittenKeeping, WrittenProblem?)
    ) {
        // Act
        let keeping = copy.keeping
        let problem = copy.problem

        // Assert
        #expect(keeping == said.0)
        #expect(problem == said.1)
    }

    @Test(arguments: keeps)
    func onlyAnUnreadableOneBeforeIsSetAsideAndNeitherItNorANewerOneIsKeptOverUnasked(
        _ copy: WrittenHere, keeps: (setsAsideFirst: Bool, unasked: Bool)
    ) {
        // Act
        let setsAsideFirst = copy.setsAsideBeforeKeeping
        let keepsUnasked = copy.keepsAChangeUnasked

        // Assert
        #expect(setsAsideFirst == keeps.setsAsideFirst)
        #expect(keepsUnasked == keeps.unasked)
    }
}

/// Each case of the copy written here, without what it holds: Swift lists
/// the cases of an enum only when they hold nothing.
private enum WrittenHereKind: CaseIterable {
    case notReadYet, unreadable, waitingOverUnreadable, notKeptOverUnreadable, kept, waiting,
        notKept

    /// `copy`'s case. With no `default`, a case added to the copy fails to
    /// compile here until it is given a kind, which `everyKindHasAState`
    /// then wants in `states`.
    init(_ copy: ReviewModel.WrittenHere) {
        switch copy {
        case .notReadYet: self = .notReadYet
        case .unreadable: self = .unreadable
        case .waitingOverUnreadable: self = .waitingOverUnreadable
        case .notKeptOverUnreadable: self = .notKeptOverUnreadable
        case .kept: self = .kept
        case .waiting: self = .waiting
        case .notKept: self = .notKept
        }
    }
}
