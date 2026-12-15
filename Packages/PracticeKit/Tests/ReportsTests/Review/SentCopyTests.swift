import Foundation
import Reports
import Testing

/// This Mac's copy of the reply as last sent, moved by what reading and
/// keeping it come to: read only until it is, or again by Try Again
/// while it couldn't be; set aside first, when it couldn't be read,
/// before a reply sent is kept over it.
struct SentCopyTests {
    typealias SentCopy = ReviewModel.SentCopy
    typealias SentProblem = ReviewModel.SentProblem

    private static let folder = URL(filePath: "/Replies", directoryHint: .isDirectory)
    private static let damaged = folder.appending(path: "Sam.damaged.json")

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

    /// Every state, each with a reply where it holds one, and a state of
    /// every case, which `everyKindHasAState` checks. Each table below has
    /// a row for each, in this order, which
    /// `eachTableHasARowForEveryStateInTurn` checks: a state added here
    /// names every table still missing its row.
    private static let states: [SentCopy] = [
        .notReadYet, .kept(steadyWeek), .unreadable, .damaged(keptAs: damaged), .newerVersion,
        .notKept(steadyWeek), .notKeptOverUnreadable(steadyWeek),
    ]

    /// Whether a read concerns each: only one not read yet, or one
    /// unreadable, which Try Again reads again.
    private static let takesARead: [(SentCopy, Bool)] = [
        (.notReadYet, true),
        (.kept(steadyWeek), false),
        (.unreadable, true),
        (.damaged(keptAs: damaged), false),
        (.newerVersion, false),
        (.notKept(steadyWeek), false),
        (.notKeptOverUnreadable(steadyWeek), false),
    ]

    /// Whether each sets the copy before aside first, before a reply sent
    /// is kept over it.
    private static let setsAside: [(SentCopy, Bool)] = [
        (.notReadYet, false),
        (.kept(steadyWeek), false),
        (.unreadable, true),
        (.damaged(keptAs: damaged), false),
        (.newerVersion, false),
        (.notKept(steadyWeek), false),
        (.notKeptOverUnreadable(steadyWeek), true),
    ]

    /// What each comes to when a reply sent, "Mind the bridge.", couldn't
    /// be kept: the copy before still set aside first if it couldn't be
    /// read; a newer version's was gone, as the keep found.
    private static let keepsFailing: [(SentCopy, SentCopy)] = [
        (.notReadYet, .notKept(mindTheBridge)),
        (.kept(steadyWeek), .notKept(mindTheBridge)),
        (.unreadable, .notKeptOverUnreadable(mindTheBridge)),
        (.damaged(keptAs: damaged), .notKept(mindTheBridge)),
        (.newerVersion, .notKept(mindTheBridge)),
        (.notKept(steadyWeek), .notKept(mindTheBridge)),
        (.notKeptOverUnreadable(steadyWeek), .notKeptOverUnreadable(mindTheBridge)),
    ]

    /// What each comes to when a reply sent, "Mind the bridge.", wasn't
    /// kept over a copy before it that couldn't be read: set aside first
    /// next time, unless read as a newer version's, never moved.
    private static let unreadablesFound: [(SentCopy, SentCopy)] = [
        (.notReadYet, .notKeptOverUnreadable(mindTheBridge)),
        (.kept(steadyWeek), .notKeptOverUnreadable(mindTheBridge)),
        (.unreadable, .notKeptOverUnreadable(mindTheBridge)),
        (.damaged(keptAs: damaged), .notKeptOverUnreadable(mindTheBridge)),
        (.newerVersion, .newerVersion),
        (.notKept(steadyWeek), .notKeptOverUnreadable(mindTheBridge)),
        (.notKeptOverUnreadable(steadyWeek), .notKeptOverUnreadable(mindTheBridge)),
    ]

    /// What the window says of each.
    private static let problems: [(SentCopy, SentProblem?)] = [
        (.notReadYet, nil),
        (.kept(steadyWeek), nil),
        (.unreadable, .notRead),
        (.damaged(keptAs: damaged), .damaged(keptAs: damaged)),
        (.newerVersion, .newerVersion),
        (.notKept(steadyWeek), .notKept(steadyWeek)),
        (.notKeptOverUnreadable(steadyWeek), .notKept(steadyWeek)),
    ]

    /// The reply sent that a reply written, read late, goes on from with
    /// each: the one read, and none while none was.
    private static let goesOnFrom: [(SentCopy, ReplyDraft?)] = [
        (.notReadYet, nil),
        (.kept(steadyWeek), steadyWeek),
        (.unreadable, nil),
        (.damaged(keptAs: damaged), nil),
        (.newerVersion, nil),
        (.notKept(steadyWeek), nil),
        (.notKeptOverUnreadable(steadyWeek), nil),
    ]

    /// Each table's states, by its name: Swift can't list a type's static
    /// properties, so a table is checked only once it is named here.
    private static let tables: [(String, [SentCopy])] = [
        ("takesARead", takesARead.map(\.0)), ("setsAside", setsAside.map(\.0)),
        ("keepsFailing", keepsFailing.map(\.0)),
        ("unreadablesFound", unreadablesFound.map(\.0)), ("problems", problems.map(\.0)),
        ("goesOnFrom", goesOnFrom.map(\.0)),
    ]

    /// What each read comes to, from a copy not read yet or unreadable.
    private static let reads: [(Result<ReplyDraft, ReplyDrafts.Failure>, SentCopy)] = [
        (.success(steadyWeek), .kept(steadyWeek)),
        (.failure(.unreadable), .unreadable),
        (.failure(.damaged(setAside: "Sam.damaged.json")), .damaged(keptAs: damaged)),
        (.failure(.newerVersion), .newerVersion),
    ]

    @Test func everyKindHasAState() {
        // Act
        let kinds = Set(Self.states.map(SentCopyKind.init))

        // Assert
        #expect(kinds == Set(SentCopyKind.allCases))
    }

    @Test(arguments: tables)
    func eachTableHasARowForEveryStateInTurn(_ table: String, rows: [SentCopy]) {
        // Act & Assert
        #expect(rows == Self.states, "\(table)")
    }

    @Test(arguments: takesARead)
    func onlyOneNotReadYetOrUnreadableAwaitsARead(_ copy: SentCopy, awaits: Bool) {
        // Act
        let awaitsRead = copy.awaitsRead

        // Assert
        #expect(awaitsRead == awaits)
    }

    @Test(arguments: takesARead.filter(\.1).map(\.0), reads)
    func aCopyNotReadYetOrUnreadableIsWhatItsReadFinds(
        _ copy: SentCopy, read: (Result<ReplyDraft, ReplyDrafts.Failure>, SentCopy)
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
    func aReadConcernsNoCopyTheWindowWentOnFrom(_ copy: SentCopy) {
        // Arrange
        var read = copy

        // Act
        let took = read.read(.success(Self.mindTheBridge), in: Self.folder)

        // Assert
        #expect(!took)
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

    @Test(arguments: keepsFailing)
    func aReplySentThatCouldntBeKeptWaitsForTryAgainAsSentOverWhatWasThere(
        _ copy: SentCopy, after: SentCopy
    ) {
        // Arrange
        var copy = copy

        // Act
        copy.couldNotKeep(Self.mindTheBridge)

        // Assert
        #expect(copy == after)
    }

    @Test(arguments: unreadablesFound)
    func anUnreadableCopyNotSetAsideIsSetAsideFirstWhenTriedAgainUnlessANewerVersions(
        _ copy: SentCopy, after: SentCopy
    ) {
        // Arrange
        var copy = copy

        // Act
        copy.foundUnreadable(keeping: Self.mindTheBridge)

        // Assert
        #expect(copy == after)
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

    @Test(arguments: setsAside)
    func onlyACopyThatCouldntBeReadIsSetAsideBeforeAReplyIsKept(
        _ copy: SentCopy, setsAside: Bool
    ) {
        // Act
        let isSetAside = copy.setsAsideBeforeKeeping

        // Assert
        #expect(isSetAside == setsAside)
    }

    @Test(arguments: problems)
    func eachCopyIsSaidAsItsTroubleIs(_ copy: SentCopy, said: SentProblem?) {
        // Act
        let problem = copy.problem

        // Assert
        #expect(problem == said)
    }

    @Test(arguments: goesOnFrom)
    func aReplyWrittenReadLateGoesOnFromACopyReadAloneAndIsAsWrittenWithNone(
        _ copy: SentCopy, sent: ReplyDraft?
    ) {
        // Arrange: written here since a send of "A steady week."
        var written = ReplyDraft()
        written.onAllTheDays = "A steady week. Mind the bridge."

        // Act
        let going = copy.goingOn(written)

        // Assert: the comment under the identity sent, if one was read
        #expect(going == sent.map(written.goingOn(from:)) ?? written)
    }
}

/// Each case of the sent copy, without what it holds: Swift lists
/// the cases of an enum only when they hold nothing.
private enum SentCopyKind: CaseIterable {
    case notReadYet, kept, unreadable, damaged, newerVersion, notKept, notKeptOverUnreadable

    /// `copy`'s case. With no `default`, a case added to the copy fails to
    /// compile here until it is given a kind, which `everyKindHasAState`
    /// then wants in `states`.
    init(_ copy: ReviewModel.SentCopy) {
        switch copy {
        case .notReadYet: self = .notReadYet
        case .kept: self = .kept
        case .unreadable: self = .unreadable
        case .damaged: self = .damaged
        case .newerVersion: self = .newerVersion
        case .notKept: self = .notKept
        case .notKeptOverUnreadable: self = .notKeptOverUnreadable
        }
    }
}
