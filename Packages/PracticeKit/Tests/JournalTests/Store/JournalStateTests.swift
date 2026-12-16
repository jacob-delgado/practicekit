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
        (Self.folder, .fails(.notOpened(.newer)), .unavailable(.notOpened(.newer))),
        (Self.folder, .fails(.openElsewhere), .unavailable(.openElsewhere)),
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
            State.unavailable(.saveFailed(.full))
        ),
        (.open("journal"), nil, .unavailable(.saveFailed(nil))),
        (.unavailable(.notOpened(.incomplete)), .full, .unavailable(.notOpened(.incomplete))),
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
        (State.unavailable(.saveFailed(nil)), Opening.opens, State.open("journal")),
        (
            .unavailable(.notOpened(.couldNotOpen)), .fails(.notOpened(.unavailable(.full))),
            .unavailable(.notOpened(.unavailable(.full)))
        ),
        (
            .unavailable(.openElsewhere), .fails(.notOpened(.incomplete)),
            .unavailable(.notOpened(.incomplete))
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
        (.open("journal"), .fails(.notOpened(.newer)), .unavailable(.notOpened(.newer))),
        (.unavailable(.saveFailed(.noPermission)), .opens, .open("journal")),
        (.noLocation, .opens, .noLocation),
    ])
    private func reopen(from state: State, opening: Opening, comesTo expected: State) {
        // Act
        let next = state.reopened { opening.result }

        // Assert
        #expect(next == expected)
    }

    @Test(arguments: [
        (State.open("journal"), "journal" as String?),
        (.unavailable(.saveFailed(nil)), nil),
        (.noLocation, nil),
    ])
    private func theOpenJournal(of state: State, is expected: String?) {
        // Act & Assert
        #expect(state.opened == expected)
    }
}
