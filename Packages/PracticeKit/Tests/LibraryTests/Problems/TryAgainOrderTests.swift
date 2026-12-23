import Foundation
import Library
import Testing

/// The order Try Again redoes failed work in, and what the notice names
/// after: the person's saves first, each failure taken out only as it is
/// redone, and the notice naming what it named before, whatever failed
/// again.
@MainActor
struct TryAgainOrderTests {
    private struct Failure: Error {}

    private static let song = URL(filePath: "/Users/sam/Music/PracticeKit/Song A")
    private static let sections = song.appending(path: "sections.json")
    private static let settings = song.appending(path: "practice.json")

    private let problems = LibraryProblems()

    /// A screen that read `file`, `what` of the song, finding nothing.
    private func reads(_ what: String, file: URL) -> SongFileReads {
        let reads = SongFileReads(problems: problems)
        reads.read(what, file: file) {}
        return reads
    }

    /// A save of the person's, tried again first, still takes the notice
    /// when it fails again: older work that failed again doesn't.
    @Test func thePersonsSaveStillTakesTheNoticeFromOlderWorkFailingAgain() {
        // Arrange: older work couldn't be done, then the person's own
        // speed couldn't be saved
        let reads = reads("Song A's settings", file: Self.settings)
        problems.attempt(.couldNot("remove the setlist")) { throw Failure() }
        reads.save("speed", ofSong: "Song A", file: Self.settings) { throw Failure() }

        // Act
        problems.tryAgain()

        // Assert
        #expect(problems.message?.hasPrefix("Still couldn't save Song A's speed.") == true)
    }

    /// The latest failure keeps the notice after Try Again, though work
    /// older than it was tried again after it.
    @Test func theLatestFailureStillTakesTheNoticeAfterTryAgain() {
        // Arrange
        problems.attempt(.couldNot("remove the setlist")) { throw Failure() }
        problems.attempt(.notSaved("your goal")) { throw Failure() }

        // Act
        problems.tryAgain()

        // Assert
        #expect(problems.message?.hasPrefix("Still couldn't save your goal.") == true)
    }

    /// Try Again makes the person's saves before anything else, so a
    /// song file read again reads what a save of it wrote, though the
    /// read failed first.
    @Test func aReadTriedAgainReadsWhatTheSaveTriedBeforeItWrote() throws {
        // Arrange: one window couldn't read the sections, then another
        // couldn't save them; each works when tried again
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appending(path: "sections.json")
        var isReadAgain = false
        var read: String?
        let unread = SongFileReads(problems: problems)
        unread.read("Song A's sections", file: file) {
            guard isReadAgain else {
                isReadAgain = true
                throw Failure()
            }
            read = try String(contentsOf: file, encoding: .utf8)
        }
        unread.sayUnread()
        var isSavedAgain = false
        reads("Song A's sections", file: file).save("sections", ofSong: "Song A", file: file) {
            guard isSavedAgain else {
                isSavedAgain = true
                throw Failure()
            }
            try folder.write("[\"Verse\"]", at: "sections.json")
        }

        // Act
        problems.tryAgain()

        // Assert
        #expect(read == "[\"Verse\"]")
        #expect(!unread.isUnread(file))
    }

    /// How a screen reads from the journal: as work done at once; as a
    /// read whose value it shows, which Try Again begins anew through the
    /// screen; or as work that waits, which Try Again has its caller
    /// begin anew, later, as Progress reads.
    enum Reading: CaseIterable {
        case atOnce, shown, waited
    }

    /// Reads `problem` as `reading` does, failing.
    private func readFailing(_ problem: LibraryProblems.Problem, as reading: Reading) async {
        switch reading {
        case .atOnce:
            problems.attempt(problem) { throw Failure() }
        case .shown:
            readShownFailing(problem)
        case .waited:
            await problems.attempt(problem, beginAgain: {}, { throw Failure() })
        }
    }

    /// Reads `problem` as a screen that shows its value does, failing,
    /// and again so when Try Again reads it anew.
    private func readShownFailing(_ problem: LibraryProblems.Problem) {
        let readAgain: @MainActor () -> Void = { readShownFailing(problem) }
        let _: Int? = problems.read(problem, readAgain: readAgain) { throw Failure() }
    }

    /// Once Try Again got work done, the window reads its screens again
    /// (``LibraryProblems/retriesThatWorked``). A read that fails there
    /// is the failure Try Again just said again, still in its place: the
    /// notice names what it named, and the read is still "Still".
    @Test(
        arguments: Reading.allCases,
        [
            ([String](), "Still couldn't read today's goals from your practice history."),
            (["your goal"], "Still couldn't save your goal."),
        ])
    func aReadFailingAgainAsTheWindowReadsAgainKeepsItsPlace(
        reading: Reading, saves: (failingAgain: [String], named: String)
    ) async {
        // Arrange: today's goals couldn't be read, then the saves; the
        // lesson day saves when tried again
        let goals = LibraryProblems.Problem.notRead("today's goals")
        await readFailing(goals, as: reading)
        for save in saves.failingAgain {
            problems.attempt(.notSaved(save)) { throw Failure() }
        }
        var isTriedAgain = false
        problems.attempt(.notSaved("the lesson day")) {
            guard isTriedAgain else {
                isTriedAgain = true
                throw Failure()
            }
        }
        problems.tryAgain()
        if reading == .waited {
            // Its caller begins it anew once Try Again has asked it to.
            await readFailing(goals, as: .waited)
        }

        // Act: the window reads again, as Try Again saved the lesson day
        await readFailing(goals, as: reading)

        // Assert
        #expect(problems.message?.hasPrefix(saves.named) == true)
    }

    /// Try Again takes each failure out of the notice only as it redoes
    /// it, so work it redoes first finds the saves it has yet to redo
    /// still waiting.
    @Test func workTriedAgainFindsTheSavesYetToBeTriedStillWaiting() {
        // Arrange: two of the person's saves failed, the first to work
        // when tried again
        var isTriedAgain = false
        var wasWaiting = false
        problems.attempt(.notSaved("your goal")) { [problems] in
            guard isTriedAgain else {
                isTriedAgain = true
                throw Failure()
            }
            wasWaiting = problems.isSaveWaiting(of: Self.sections)
        }
        let reads = reads("Song A's sections", file: Self.sections)
        reads.save("sections", ofSong: "Song A", file: Self.sections) { throw Failure() }

        // Act
        problems.tryAgain()

        // Assert
        #expect(wasWaiting)
    }
}
