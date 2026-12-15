import Foundation
import Reports
import Testing

/// This Mac's copy of the reply as last sent, moved by what reading and
/// keeping it come to: read only until it is, or again by Try Again
/// while it couldn't be; set aside first, when it couldn't be read,
/// before a reply sent is kept over it.
struct SentCopyTests {
    typealias SentCopy = ReviewModel.SentCopy

    private static let folder = URL(filePath: "/Replies", directoryHint: .isDirectory)

    /// A reply sent: "A steady week."
    private static let steadyWeek: ReplyDraft = {
        var sent = ReplyDraft()
        sent.onAllTheDays = "A steady week."
        return sent
    }()

    /// Another: "Mind the bridge."
    private static let mindTheBridge: ReplyDraft = {
        var sent = ReplyDraft()
        sent.onAllTheDays = "Mind the bridge."
        return sent
    }()

    /// Every state, each with a reply where it holds one.
    private static let states: [SentCopy] = [
        .notReadYet, .kept(steadyWeek), .unreadable,
        .damaged(keptAs: folder.appending(path: "Sam.damaged.json")), .newerVersion,
        .notKept(steadyWeek), .notKeptOverUnreadable(steadyWeek),
    ]

    /// What each read comes to, from a copy not read yet or unreadable.
    private static let reads: [(Result<ReplyDraft, ReplyDrafts.Failure>, SentCopy)] = [
        (.success(steadyWeek), .kept(steadyWeek)),
        (.failure(.unreadable), .unreadable),
        (
            .failure(.damaged(setAside: "Sam.damaged.json")),
            .damaged(keptAs: folder.appending(path: "Sam.damaged.json"))
        ),
        (.failure(.newerVersion), .newerVersion),
    ]

    @Test(arguments: [SentCopy.notReadYet, .unreadable], reads)
    func aCopyNotReadYetOrUnreadableIsWhatItsReadFinds(
        _ copy: SentCopy, read: (Result<ReplyDraft, ReplyDrafts.Failure>, SentCopy)
    ) {
        // Arrange
        var copy = copy

        // Act
        copy.read(read.0, in: Self.folder)

        // Assert
        #expect(copy == read.1)
    }

    @Test(arguments: [
        SentCopy.kept(steadyWeek), .damaged(keptAs: folder.appending(path: "Sam.damaged.json")),
        .newerVersion, .notKept(steadyWeek), .notKeptOverUnreadable(steadyWeek),
    ])
    func aReadConcernsNoCopyTheWindowWentOnFrom(_ copy: SentCopy) {
        // Arrange
        var read = copy

        // Act
        read.read(.success(Self.mindTheBridge), in: Self.folder)

        // Assert
        #expect(read == copy)
    }

    @Test(arguments: states)
    func aReplyKeptAsSentIsWhatTheReportGoesOnFrom(_ copy: SentCopy) {
        // Arrange
        var copy = copy

        // Act
        copy.keptAsSent(Self.mindTheBridge)

        // Assert
        #expect(copy == .kept(Self.mindTheBridge))
        #expect(copy.problem == nil)
    }

    @Test(arguments: states)
    func aReplySentThatCouldntBeKeptWaitsForTryAgainAsSent(_ copy: SentCopy) {
        // Arrange
        var copy = copy

        // Act
        copy.couldNotKeep(Self.mindTheBridge)

        // Assert
        #expect(copy == .notKept(Self.mindTheBridge))
        #expect(!copy.setsAsideBeforeKeeping)
    }

    @Test(arguments: states)
    func anUnreadableCopyNotSetAsideIsSetAsideFirstWhenTriedAgain(_ copy: SentCopy) {
        // Arrange
        var copy = copy

        // Act
        copy.couldNotSetAside(keeping: Self.mindTheBridge)

        // Assert
        #expect(copy == .notKeptOverUnreadable(Self.mindTheBridge))
        #expect(copy.setsAsideBeforeKeeping)
        #expect(copy.problem == .notKept(Self.mindTheBridge))
    }

    @Test(arguments: states)
    func aNewerVersionsCopyFoundAsAReplyIsKeptIsNeverKeptOver(_ copy: SentCopy) {
        // Arrange
        var copy = copy

        // Act
        copy.foundANewerVersion()

        // Assert
        #expect(copy == .newerVersion)
        #expect(!copy.setsAsideBeforeKeeping)
    }

    @Test(arguments: zip(states, [false, false, true, false, false, false, true]))
    func onlyACopyThatCouldntBeReadIsSetAsideBeforeAReplyIsKept(
        _ copy: SentCopy, setsAside: Bool
    ) {
        // Act
        let isSetAside = copy.setsAsideBeforeKeeping

        // Assert
        #expect(isSetAside == setsAside)
    }

    @Test(
        arguments: zip(
            states,
            [
                nil, nil, .notRead,
                .damaged(keptAs: folder.appending(path: "Sam.damaged.json")), .newerVersion,
                .notKept(steadyWeek), .notKept(steadyWeek),
            ] as [ReviewModel.DraftProblem?]))
    func eachCopyIsSaidAsItsTroubleIs(_ copy: SentCopy, said: ReviewModel.DraftProblem?) {
        // Act
        let problem = copy.problem

        // Assert
        #expect(problem == said)
    }

    @Test func aReplyWrittenReadLateGoesOnFromACopyRead() {
        // Arrange: written here since a send of "A steady week."
        var written = ReplyDraft()
        written.onAllTheDays = "A steady week. Mind the bridge."

        // Act
        let going = SentCopy.kept(Self.steadyWeek).goingOn(written)

        // Assert: the comment under the identity sent
        #expect(going == written.goingOn(from: Self.steadyWeek))
        #expect(going != written)
    }

    @Test(arguments: states.filter { if case .kept = $0 { false } else { true } })
    func aReplyWrittenReadLateIsAsWrittenWithNoCopyReadToGoOnFrom(_ copy: SentCopy) {
        // Arrange
        var written = ReplyDraft()
        written.onAllTheDays = "A steady week. Mind the bridge."

        // Act
        let going = copy.goingOn(written)

        // Assert
        #expect(going == written)
    }
}
