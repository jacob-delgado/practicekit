import Foundation
import Library
import Testing

/// Each UI-test launch sweeps what earlier launches left in the temporary
/// folder; a launch still running keeps its own, as two runs of the UI
/// tests at once deleted each other's journal (2026-12-24).
struct LaunchLeftoversTests {
    static let prefixes = ["Launch-", "Report-"]
    /// The run of the launch that sweeps, in each test.
    static let run = LaunchLeftovers.Run(token: "this run")
    /// Another run of the UI tests, at once, as on 2026-12-24.
    static let anotherRun = LaunchLeftovers.Run(token: "another run")

    @Test func whatEndedLaunchesLeftGoesAndTheRestStays() throws {
        // Arrange: an ended launch's library, with its lock let go over a
        // minute ago, and its report; a folder no one may open; an item
        // named otherwise; and one made since this launch began
        let shared = try TemporaryFolder()
        defer { shared.remove() }
        let ended = try Self.folder("Launch-ended", in: shared, madeAgo: 0)
        _ = try LaunchLeftovers.hold(in: ended, for: Self.anotherRun)
        try Self.date(ended.appending(path: LaunchLeftovers.lockFileName), madeAgo: 120)
        try Self.date(ended, madeAgo: 120)
        let report = try Self.file("Report-ended", in: shared, madeAgo: 120)
        let closed = try Self.folder("Launch-closed", in: shared, madeAgo: 0)
        try Self.folder("Song", in: closed, madeAgo: 120)
        try Self.date(closed, madeAgo: 120)
        try Self.close(closed)
        let other = try Self.file("Other", in: shared, madeAgo: 120)
        let since = try Self.folder("Launch-since", in: shared, madeAgo: 0)
        let launched = Date.now.addingTimeInterval(-60)

        // Act
        LaunchLeftovers(in: shared.url, prefixes: Self.prefixes)
            .sweep(launchedAt: launched, in: Self.run)

        // Assert
        #expect(!Self.exists(ended))
        #expect(!Self.exists(report))
        #expect(!Self.exists(closed))
        #expect(Self.exists(other))
        #expect(Self.exists(since))
    }

    /// Whichever run it is, the sweeping launch's own or another, a launch
    /// holding its lock runs: its run decides only for a lock let go.
    @Test(arguments: [Self.run, Self.anotherRun])
    func aRunningLaunchKeepsItsFolderAndWhatItMadeSince(of runningRun: LaunchLeftovers.Run) throws {
        // Arrange: a launch still running, holding its lock in its library,
        // with a model made since; an ended launch's library from before it
        let shared = try TemporaryFolder()
        defer { shared.remove() }
        let ended = try Self.folder("Launch-ended", in: shared, madeAgo: 120)
        let running = try Self.folder("Launch-running", in: shared, madeAgo: 0)
        let leftovers = LaunchLeftovers(in: shared.url, prefixes: Self.prefixes)
        let model: URL
        do {
            let hold = try LaunchLeftovers.hold(in: running, for: runningRun)
            model = try Self.folder("Launch-model", in: shared, madeAgo: 0)

            // Act: a launch that began after it sweeps
            withExtendedLifetime(hold) {
                leftovers.sweep(launchedAt: .now.addingTimeInterval(60), in: Self.run)
            }

            // Assert: the running launch keeps its library and model
            #expect(Self.exists(running))
            #expect(Self.exists(model))
            #expect(!Self.exists(ended))
        }

        // Act: it ended over a minute ago, and another launch sweeps
        try Self.date(running.appending(path: LaunchLeftovers.lockFileName), madeAgo: 120)
        leftovers.sweep(launchedAt: .now.addingTimeInterval(60), in: Self.run)

        // Assert: gone
        #expect(!Self.exists(running))
        #expect(!Self.exists(model))
    }

    @Test func aRelaunchKeepsTheLibraryItGoesOnWith() throws {
        // Arrange: the launch before quit; the relaunch goes on with its
        // library, holding the same lock, and makes a model of its own
        let shared = try TemporaryFolder()
        defer { shared.remove() }
        let library = try Self.folder("Launch-library", in: shared, madeAgo: 0)
        _ = try LaunchLeftovers.hold(in: library, for: Self.anotherRun)
        try Self.date(library.appending(path: LaunchLeftovers.lockFileName), madeAgo: 120)
        try Self.date(library, madeAgo: 120)
        let relaunch = try LaunchLeftovers.hold(in: library, for: Self.anotherRun)
        let model = try Self.folder("Launch-model", in: shared, madeAgo: 60)

        // Act: a launch that began after it sweeps
        withExtendedLifetime(relaunch) {
            LaunchLeftovers(in: shared.url, prefixes: Self.prefixes)
                .sweep(launchedAt: .now.addingTimeInterval(60), in: Self.run)
        }

        // Assert
        #expect(Self.exists(library))
        #expect(Self.exists(model))
    }

    /// Between a launch's quit and its relaunch, nothing holds its
    /// library's lock, as the test ends the app before opening it again.
    /// A sweep then, by another run's launch, keeps the library: a hold
    /// keeps its lock touched while held, and a lock touched within the
    /// last moments counts as a launch's still.
    @Test func aLibraryBetweenItsLaunchesIsKept() throws {
        // Arrange: the launch before, from two minutes ago, quit; its
        // lock last touched as it ran, five seconds ago; a model it made
        let shared = try TemporaryFolder()
        defer { shared.remove() }
        let library = try Self.folder("Launch-library", in: shared, madeAgo: 0)
        _ = try LaunchLeftovers.hold(in: library, for: Self.anotherRun)
        let lock = library.appending(path: LaunchLeftovers.lockFileName)
        try Self.date(lock, madeAgo: 120)
        try Self.touch(lock, ago: 5)
        try Self.date(library, madeAgo: 120)
        let model = try Self.folder("Launch-model", in: shared, madeAgo: 60)

        // Act: another run's launch, begun now, sweeps
        LaunchLeftovers(in: shared.url, prefixes: Self.prefixes)
            .sweep(launchedAt: .now, in: Self.run)

        // Assert
        #expect(Self.exists(library), "the library the relaunch goes on with")
        #expect(Self.exists(model), "what the launch before made")
    }

    /// A run of the UI tests launches the app for one test at a time, so
    /// as its next launch sweeps, one of its own that let its lock go has
    /// ended, its relaunch, if it had one, come and gone. Its library goes
    /// then, though its lock was touched moments ago: kept the while a
    /// relaunch might take, the run's last launches were all still there
    /// as it ended, eight items (2026-12-28 nightly).
    @Test func aRunsOwnEndedLaunchGoesAtItsNextLaunch() throws {
        // Arrange: the run's launch before, from two minutes ago, ended;
        // its lock last touched as it ran, five seconds ago; a model it
        // made
        let shared = try TemporaryFolder()
        defer { shared.remove() }
        let library = try Self.folder("Launch-library", in: shared, madeAgo: 0)
        _ = try LaunchLeftovers.hold(in: library, for: Self.run)
        let lock = library.appending(path: LaunchLeftovers.lockFileName)
        try Self.date(lock, madeAgo: 120)
        try Self.touch(lock, ago: 5)
        try Self.date(library, madeAgo: 120)
        let model = try Self.folder("Launch-model", in: shared, madeAgo: 60)

        // Act: the run's next launch, begun now, sweeps
        LaunchLeftovers(in: shared.url, prefixes: Self.prefixes)
            .sweep(launchedAt: .now, in: Self.run)

        // Assert
        #expect(!Self.exists(library), "the ended launch's library")
        #expect(!Self.exists(model), "what the ended launch made")
    }

    /// A hold touches its lock as it's held and every few seconds after,
    /// so the lock says the launch ran until moments before it ended.
    @Test func aHoldTouchesItsLockWhileHeld() async throws {
        // Arrange: a library whose lock was made and last touched two
        // minutes ago
        let shared = try TemporaryFolder()
        defer { shared.remove() }
        let library = try Self.folder("Launch-library", in: shared, madeAgo: 0)
        _ = try LaunchLeftovers.hold(in: library, for: Self.run)
        let lock = library.appending(path: LaunchLeftovers.lockFileName)
        try Self.date(lock, madeAgo: 120)

        // Act: held, then dated back, for the hold's next touch
        let hold = try LaunchLeftovers.hold(
            in: library, for: Self.run, touchingEvery: .milliseconds(20))
        let held = try #require(try Self.modified(lock))
        try Self.touch(lock, ago: 120)
        let touchedAgain = await Self.touch(of: lock, after: .now.addingTimeInterval(-60))

        // Assert
        withExtendedLifetime(hold) {}
        #expect(held > .now.addingTimeInterval(-60), "touched as it was held")
        #expect(touchedAgain != nil, "touched again while held")
    }

    /// A sweep looks at each lock by taking it alone for a moment, so a
    /// launch holding its lock just then waits for the look to end,
    /// rather than run without it.
    @Test func aHoldWaitsForASweepLookingAtItsLock() async throws {
        // Arrange: a sweep's look at the library's lock
        let shared = try TemporaryFolder()
        defer { shared.remove() }
        let library = try Self.folder("Launch-library", in: shared, madeAgo: 0)
        let lock = library.appending(path: LaunchLeftovers.lockFileName)
        let look = open(lock.path(percentEncoded: false), O_RDONLY | O_CREAT, 0o644)
        try #require(flock(look, LOCK_EX) == 0)

        // Act: the launch holds its lock on a thread of its own, as it
        // waits for the look, which ends a fifth of a second later: the
        // wait is the kernel's, in flock, which nothing outside the
        // thread can see, so the test gives it the time to begin
        async let held: LaunchLeftovers.Hold = withCheckedThrowingContinuation { holding in
            Thread {
                holding.resume(
                    with: Result { try LaunchLeftovers.hold(in: library, for: Self.anotherRun) })
            }
            .start()
        }
        try await Task.sleep(for: .milliseconds(200))
        Darwin.close(look)
        let hold = try await held

        // Assert: held, so a launch after it keeps the library
        withExtendedLifetime(hold) {
            LaunchLeftovers(in: shared.url, prefixes: Self.prefixes)
                .sweep(launchedAt: .now.addingTimeInterval(60), in: Self.run)
        }
        #expect(Self.exists(library))
    }

    @discardableResult
    private static func folder(
        _ name: String, in shared: TemporaryFolder, madeAgo seconds: Double
    )
        throws -> URL
    {
        try folder(name, in: shared.url, madeAgo: seconds)
    }

    @discardableResult
    private static func folder(
        _ name: String, in parent: URL, madeAgo seconds: Double
    ) throws
        -> URL
    {
        let folder = parent.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try date(folder, madeAgo: seconds)
        return folder
    }

    private static func file(
        _ name: String, in shared: TemporaryFolder, madeAgo seconds: Double
    )
        throws -> URL
    {
        let file = try shared.write("a report", at: name)
        try date(file, madeAgo: seconds)
        return file
    }

    /// Dates `item` as made, and last changed, `seconds` ago.
    private static func date(_ item: URL, madeAgo seconds: Double) throws {
        guard seconds > 0 else { return }
        let made = Date.now.addingTimeInterval(-seconds)
        try FileManager.default.setAttributes(
            [.creationDate: made, .modificationDate: made],
            ofItemAtPath: item.path(percentEncoded: false))
    }

    /// Dates `item` as last changed `seconds` ago, when it was made as
    /// it was.
    private static func touch(_ item: URL, ago seconds: Double) throws {
        try FileManager.default.setAttributes(
            [.modificationDate: Date.now.addingTimeInterval(-seconds)],
            ofItemAtPath: item.path(percentEncoded: false))
    }

    /// When `item` was last changed.
    private static func modified(_ item: URL) throws -> Date? {
        try item.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    /// When `lock` was touched after `since`, waiting at most ten seconds
    /// for it; nil if it wasn't. The touches are the clock's, as a hold's
    /// are, and the file's date is all a test sees of them, so it looks
    /// every 20 ms.
    private static func touch(of lock: URL, after since: Date) async -> Date? {
        for _ in 0..<500 {
            do {
                if let touched = try modified(lock), touched > since { return touched }
                try await Task.sleep(for: .milliseconds(20))
            } catch {
                return nil
            }
        }
        return nil
    }

    /// Locks `folder` and every folder in it against changes, as a test's
    /// locked song or replies folder is.
    private static func close(_ folder: URL) throws {
        for child in try FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil)
        {
            try FileManager.default.setAttributes(
                [.posixPermissions: 0], ofItemAtPath: child.path(percentEncoded: false))
        }
        try FileManager.default.setAttributes(
            [.posixPermissions: 0], ofItemAtPath: folder.path(percentEncoded: false))
    }

    private static func exists(_ item: URL) -> Bool {
        FileManager.default.fileExists(atPath: item.path(percentEncoded: false))
    }
}
