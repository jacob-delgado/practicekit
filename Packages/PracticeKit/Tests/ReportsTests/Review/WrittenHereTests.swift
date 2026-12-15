import Foundation
import Reports
import Testing

/// This Mac's copy of the reply as written here, over the one written
/// before: read only until it is, or again by Try Again while nothing is
/// written over one that couldn't be read; a change waits its half
/// second, cancelling the keep before it; a keep sets aside first one
/// that couldn't be read, and what's said of a damaged one or a newer
/// version's stays said.
struct WrittenHereTests {
    typealias WrittenHere = ReviewModel.WrittenHere
    typealias Keep = Task<Void, Never>

    private static let folder = URL(filePath: "/Replies", directoryHint: .isDirectory)
    private static let damaged = folder.appending(path: "Sam.written.damaged.json")
    /// The keep waiting in a state.
    private static let waited = Keep {}
    /// The keep of a change made in a test.
    private static let next = Keep {}

    /// Every state, a keep waiting where one does; and over each, one
    /// damaged or a newer version's where that tells them apart.
    private static let states: [WrittenHere] = [
        .notReadYet, .unreadable, .waitingOverUnreadable(keep: waited), .notKeptOverUnreadable,
        .kept(over: .nothingToSay), .kept(over: .damaged(keptAs: damaged)),
        .kept(over: .newerVersion), .waiting(keep: waited, over: .damaged(keptAs: damaged)),
        .waiting(keep: waited, over: .newerVersion), .notKept(over: .nothingToSay),
        .notKept(over: .newerVersion),
    ]

    /// What each read comes to, from one not read yet or unreadable.
    private static let reads: [(Result<ReplyDraft?, ReplyDrafts.Failure>, WrittenHere)] = [
        (.success(ReplyDraft()), .kept(over: .nothingToSay)),
        (.success(nil), .kept(over: .nothingToSay)),
        (.failure(.unreadable), .unreadable),
        (
            .failure(.damaged(setAside: "Sam.written.damaged.json")),
            .kept(over: .damaged(keptAs: damaged))
        ),
        (.failure(.newerVersion), .kept(over: .newerVersion)),
    ]

    @Test(arguments: [WrittenHere.notReadYet, .unreadable], reads)
    func oneNotReadYetOrUnreadableWithNothingWrittenIsWhatItsReadFinds(
        _ copy: WrittenHere, read: (Result<ReplyDraft?, ReplyDrafts.Failure>, WrittenHere)
    ) {
        // Arrange
        var copy = copy

        // Act
        copy.read(read.0, in: Self.folder)

        // Assert
        #expect(copy == read.1)
    }

    @Test(arguments: states.dropFirst(2))
    func aReadConcernsNoneWithSomethingWrittenOrGoneOnFrom(_ copy: WrittenHere) {
        // Arrange
        var read = copy

        // Act
        read.read(.success(ReplyDraft()), in: Self.folder)

        // Assert
        #expect(read == copy)
    }

    @Test(
        arguments: zip(
            states,
            [
                (.waiting(keep: next, over: .nothingToSay), nil),
                (.waitingOverUnreadable(keep: next), nil),
                (.waitingOverUnreadable(keep: next), waited),
                (.waitingOverUnreadable(keep: next), nil),
                (.waiting(keep: next, over: .nothingToSay), nil),
                (.waiting(keep: next, over: .damaged(keptAs: damaged)), nil),
                (.waiting(keep: next, over: .newerVersion), nil),
                (.waiting(keep: next, over: .damaged(keptAs: damaged)), waited),
                (.waiting(keep: next, over: .newerVersion), waited),
                (.waiting(keep: next, over: .nothingToSay), nil),
                (.waiting(keep: next, over: .newerVersion), nil),
            ] as [(WrittenHere, Keep?)]))
    func aChangeWaitsOverWhatWasThereAndReplacesTheKeepWaiting(
        _ copy: WrittenHere, after: (WrittenHere, Keep?)
    ) {
        // Arrange
        var copy = copy

        // Act
        let replaced = copy.changed(keptBy: Self.next)

        // Assert
        #expect(copy == after.0)
        #expect(copy.keeping == .waiting)
        #expect(replaced == after.1)
    }

    @Test(
        arguments: zip(
            states,
            [
                (.kept(over: .nothingToSay), nil),
                (.kept(over: .nothingToSay), nil),
                (.kept(over: .nothingToSay), waited),
                (.kept(over: .nothingToSay), nil),
                (.kept(over: .nothingToSay), nil),
                (.kept(over: .damaged(keptAs: damaged)), nil),
                (.kept(over: .newerVersion), nil),
                (.kept(over: .damaged(keptAs: damaged)), waited),
                (.kept(over: .newerVersion), waited),
                (.kept(over: .nothingToSay), nil),
                (.kept(over: .newerVersion), nil),
            ] as [(WrittenHere, Keep?)]))
    func aKeepThatWorkedEndsTheWaitAndAnyUnreadableOneBefore(
        _ copy: WrittenHere, after: (WrittenHere, Keep?)
    ) {
        // Arrange
        var copy = copy

        // Act
        let ended = copy.keepSucceeded()

        // Assert
        #expect(copy == after.0)
        #expect(!copy.setsAsideBeforeKeeping)
        #expect(ended == after.1)
    }

    @Test(
        arguments: zip(
            states,
            [
                (.notKept(over: .nothingToSay), nil),
                (.notKeptOverUnreadable, nil),
                (.notKeptOverUnreadable, waited),
                (.notKeptOverUnreadable, nil),
                (.notKept(over: .nothingToSay), nil),
                (.notKept(over: .damaged(keptAs: damaged)), nil),
                (.notKept(over: .newerVersion), nil),
                (.notKept(over: .damaged(keptAs: damaged)), waited),
                (.notKept(over: .newerVersion), waited),
                (.notKept(over: .nothingToSay), nil),
                (.notKept(over: .newerVersion), nil),
            ] as [(WrittenHere, Keep?)]))
    func aKeepThatFailedEndsTheWaitAndKeepsAnUnreadableOneBeforeInTheWay(
        _ copy: WrittenHere, after: (WrittenHere, Keep?)
    ) {
        // Arrange
        var copy = copy

        // Act
        let ended = copy.keepFailed()

        // Assert
        #expect(copy == after.0)
        #expect(copy.keeping == .notKept)
        #expect(ended == after.1)
    }

    @Test(
        arguments: zip(
            states,
            [
                (.kept, nil), (.kept, .notRead), (.waiting, .notRead), (.notKept, .notRead),
                (.kept, nil), (.kept, .damaged(keptAs: damaged)), (.kept, .newerVersion),
                (.waiting, .damaged(keptAs: damaged)), (.waiting, .newerVersion), (.notKept, nil),
                (.notKept, .newerVersion),
            ] as [(ReviewModel.WrittenKeeping, ReviewModel.WrittenProblem?)]))
    func eachIsSaidAsItIsKeptAndAsTheOneBeforeWasFound(
        _ copy: WrittenHere, said: (ReviewModel.WrittenKeeping, ReviewModel.WrittenProblem?)
    ) {
        // Act
        let keeping = copy.keeping
        let problem = copy.problem

        // Assert
        #expect(keeping == said.0)
        #expect(problem == said.1)
    }

    @Test(
        arguments: zip(
            states,
            [
                (false, true), (true, false), (true, false), (true, false), (false, true),
                (false, true), (false, false), (false, true), (false, false), (false, true),
                (false, false),
            ]))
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
