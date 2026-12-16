import Foundation
import Journal
import Testing

/// Whether the app has its journal open, and where each event takes it.
struct JournalStateTests {
    fileprivate typealias State = JournalState<String>

    /// What opening comes to, in a test: "journal" opened, or a problem.
    fileprivate enum Opening: CustomTestStringConvertible {
        case opens
        case fails(JournalProblem)

        var result: Result<String, JournalProblem> {
            switch self {
            case .opens: .success("journal")
            case .fails(let problem): .failure(problem)
            }
        }

        var testDescription: String {
            switch self {
            case .opens: "opens"
            case .fails(let problem): "fails (\(problem))"
            }
        }
    }

    private static let folder = URL(filePath: "/Journal", directoryHint: .isDirectory)

    @Test(arguments: [
        (Self.folder as URL?, Opening.opens, State.open("journal")),
        (
            Self.folder, .fails(.notOpened(.newer)),
            .unavailable(.notOpened(.newer), triedAgain: false)
        ),
        (Self.folder, .fails(.openElsewhere), .unavailable(.openElsewhere, triedAgain: false)),
        (nil, .opens, .noLocation),
    ])
    private func launch(in folder: URL?, opening: Opening, comesTo expected: State) {
        // Act
        let state = State.launch(in: folder) { _ in opening.result }

        // Assert
        #expect(state == expected)
    }

    @Test(arguments: [
        (
            State.open("journal"), Journal.Unavailability?.some(.full),
            State.unavailable(.saveFailed(.full), triedAgain: false)
        ),
        (.open("journal"), nil, .unavailable(.saveFailed(nil), triedAgain: false)),
        (
            .unavailable(.notOpened(.incomplete), triedAgain: false), .full,
            .unavailable(.notOpened(.incomplete), triedAgain: false)
        ),
        (.noLocation, nil, .noLocation),
    ])
    private func journalClosed(
        from state: State, because unavailability: Journal.Unavailability?,
        comesTo expected: State
    ) {
        // Act
        let next = state.journalClosed(because: unavailability)

        // Assert
        #expect(next == expected)
    }

    @Test(arguments: [
        (
            State.unavailable(.saveFailed(nil), triedAgain: false), Opening.opens,
            State.open("journal")
        ),
        (
            .unavailable(.notOpened(.couldNotOpen), triedAgain: false),
            .fails(.notOpened(.unavailable(.full))),
            .unavailable(.notOpened(.unavailable(.full)), triedAgain: true)
        ),
        (
            .unavailable(.openElsewhere, triedAgain: false), .fails(.notOpened(.incomplete)),
            .unavailable(.notOpened(.incomplete), triedAgain: true)
        ),
        (.open("journal"), .fails(.notOpened(.couldNotOpen)), .open("journal")),
        (.noLocation, .opens, .noLocation),
    ])
    private func tryAgain(from state: State, opening: Opening, comesTo expected: State) {
        // Act
        let next = state.tryAgain { opening.result }

        // Assert
        #expect(next == expected)
    }

    @Test func tryAgainOpensOnlyFromUnavailable() {
        // Arrange
        var openings = 0
        let states: [State] = [.open("journal"), .noLocation]

        // Act
        for state in states {
            _ = state.tryAgain {
                openings += 1
                return .success("another")
            }
        }

        // Assert
        #expect(openings == 0)
    }

    @Test(arguments: [
        (State.open("journal"), Opening.opens, State.open("journal")),
        (
            .open("journal"), .fails(.notOpened(.newer)),
            .unavailable(.notOpened(.newer), triedAgain: false)
        ),
        (.unavailable(.saveFailed(.noPermission), triedAgain: false), .opens, .open("journal")),
        (.noLocation, .opens, .noLocation),
    ])
    private func reopen(from state: State, opening: Opening, comesTo expected: State) {
        // Act
        let next = state.reopened { opening.result }

        // Assert
        #expect(next == expected)
    }

    @Test(arguments: [
        (State.open("journal"), JournalState<String>.NewJournalOffer.notOffered),
        (.noLocation, .notOffered),
        (.unavailable(.openElsewhere, triedAgain: true), .notOffered),
        (.unavailable(.saveFailed(nil), triedAgain: false), .notOffered),
        (.unavailable(.notOpened(.couldNotOpen), triedAgain: false), .notOffered),
        (.unavailable(.notOpened(.couldNotOpen), triedAgain: true), .offered),
        (.unavailable(.notOpened(.incomplete), triedAgain: true), .offered),
        (.unavailable(.notOpened(.unavailable(.noPermission)), triedAgain: true), .offered),
        (.unavailable(.notOpened(.unavailable(.full)), triedAgain: true), .notOffered),
        (.unavailable(.notOpened(.newer), triedAgain: false), .whereBuildsShareAJournal),
    ])
    private func startANewJournal(
        in state: State, is expected: JournalState<String>.NewJournalOffer
    ) {
        // Act & Assert
        #expect(state.newJournalOffer == expected)
    }

    @Test(arguments: [
        (
            State.unavailable(.notOpened(.couldNotOpen), triedAgain: true), Opening.opens,
            State.open("journal")
        ),
        (
            .unavailable(.notOpened(.couldNotOpen), triedAgain: true),
            .fails(.notOpened(.unavailable(.full))),
            .unavailable(.notOpened(.unavailable(.full)), triedAgain: true)
        ),
        (
            .unavailable(.notOpened(.newer), triedAgain: false), .opens, .open("journal")
        ),
        (
            .unavailable(.notOpened(.couldNotOpen), triedAgain: false), .opens,
            .unavailable(.notOpened(.couldNotOpen), triedAgain: false)
        ),
        (.open("journal"), .opens, .open("journal")),
    ])
    private func startingNew(from state: State, opening: Opening, comesTo expected: State) {
        // Act
        let next = state.startingNew { opening.result }

        // Assert
        #expect(next == expected)
    }

    @Test(arguments: [
        (State.open("journal"), "journal" as String?),
        (.unavailable(.saveFailed(nil), triedAgain: false), nil),
        (.noLocation, nil),
    ])
    private func theOpenJournal(of state: State, is expected: String?) {
        // Act & Assert
        #expect(state.opened == expected)
    }
}
