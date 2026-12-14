import Pipeline
import Separation
import Testing

/// The time a download has left, from its pace: smoothed, weighted by the
/// time each reading covers, said only once steady, and set aside for
/// "waiting" while nothing comes.
struct DownloadPaceTests {
    private static let megabyte: Int64 = 1_000_000
    private static let total = 100 * megabyte
    private let start = ContinuousClock.now

    /// A megabyte a second, from `start` for `seconds`.
    private func steady(for seconds: Int) -> DownloadPace {
        var pace = DownloadPace()
        for second in 0...seconds {
            pace.note(Int64(second) * Self.megabyte, at: start + .seconds(second))
        }
        return pace
    }

    /// The seconds left that `estimate` says, if it says a time.
    private static func seconds(_ estimate: DownloadPace.Estimate?) -> Int64? {
        guard case .left(let left) = estimate else { return nil }
        return left.components.seconds
    }

    @Test func noTimeIsSaidUntilThePaceIsSteady() {
        // Arrange
        let pace = steady(for: 2)

        // Act
        let estimate = pace.estimate(of: Self.total, at: start + .seconds(2))

        // Assert
        #expect(estimate == nil)
    }

    @Test func aSteadyPaceSaysTheTimeLeft() throws {
        // Arrange: a megabyte a second, for six seconds
        let pace = steady(for: 6)

        // Act
        let left = try #require(
            Self.seconds(pace.estimate(of: Self.total, at: start + .seconds(6))))

        // Assert: 94 MB to come
        #expect(abs(left - 94) <= 1)
    }

    @Test func aBurstMovesTheTimeLeftOnlyPartWay() throws {
        // Arrange: a megabyte a second, for six seconds
        var pace = steady(for: 6)

        // Act: ten megabytes in the next second
        pace.note(16 * Self.megabyte, at: start + .seconds(7))

        // Assert: sooner, but not as if every second came that fast
        let left = try #require(
            Self.seconds(pace.estimate(of: Self.total, at: start + .seconds(7))))
        #expect(left < 84)
        #expect(left > 9)
    }

    @Test func aSlowdownIsFollowed() throws {
        // Arrange: a megabyte a second, for six seconds
        var pace = steady(for: 6)

        // Act: a quarter of that, in two readings four seconds apart
        pace.note(7 * Self.megabyte, at: start + .seconds(10))
        pace.note(8 * Self.megabyte, at: start + .seconds(14))

        // Assert: each slow reading counts for its four seconds, not one,
        // so the time goes most of the way to the 368 s the slow pace takes
        let left = try #require(
            Self.seconds(pace.estimate(of: Self.total, at: start + .seconds(14))))
        #expect(left > 200)
    }

    @Test func readingsCloserThanASecondAreGathered() throws {
        // Arrange
        var pace = DownloadPace()
        pace.note(0, at: start)

        // Act: a megabyte a second, each coming at once, then nothing
        for second in 0..<6 {
            let came = Int64(second + 1) * Self.megabyte
            pace.note(came, at: start + .milliseconds(second * 1_000 + 100))
            pace.note(came, at: start + .seconds(second + 1))
        }

        // Assert: the pace of the seconds, not of each burst or lull
        let left = try #require(
            Self.seconds(pace.estimate(of: Self.total, at: start + .seconds(6))))
        #expect(abs(left - 94) <= 1)
    }

    @Test(arguments: [2, 6])
    func nothingComingForAWhileSaysItWaits(steadyFor seconds: Int) {
        // Arrange: steady, or not yet
        let pace = steady(for: seconds)

        // Act: nothing for six seconds
        let estimate = pace.estimate(of: Self.total, at: start + .seconds(seconds + 6))

        // Assert
        #expect(estimate == .waitingForConnection)
    }

    @Test func aMomentWithNothingComingKeepsTheTime() {
        // Arrange
        let pace = steady(for: 6)

        // Act: nothing for two seconds
        let estimate = pace.estimate(of: Self.total, at: start + .seconds(8))

        // Assert
        #expect(Self.seconds(estimate) != nil)
    }

    @Test func bytesComingAgainSayTheTimeAgain() {
        // Arrange: steady, then nothing for twenty seconds
        var pace = steady(for: 6)

        // Act: a megabyte comes
        pace.note(7 * Self.megabyte, at: start + .seconds(26))

        // Assert: a time again, a long one, as the pace fell
        #expect((Self.seconds(pace.estimate(of: Self.total, at: start + .seconds(26))) ?? 0) > 300)
    }

    @Test func aSlowDownloadIsntSaidToWaitWhileItsBytesStillCome() async throws {
        // Arrange: 100 KB a second, so a mebibyte takes ten seconds
        let line = SlowLine(from: start, bytesPerSecond: 100_000)
        var readings: [(bytes: Int64, at: ContinuousClock.Instant)] = []

        // Act: half a minute of it, as the transport writes it
        try await DownloadCopy(writing: { _ in }, now: line.now)
            .run(line.bytes(3_000_000)) { readings.append(($0, line.now())) }

        // Assert: never said to wait, looked at every second
        var pace = DownloadPace()
        for second in 1...29 {
            let now = start + .seconds(second)
            for reading in readings where reading.at > now - .seconds(1) && reading.at <= now {
                pace.note(reading.bytes, at: reading.at)
            }
            #expect(
                pace.estimate(of: Self.total, at: now) != .waitingForConnection, "at \(second) s")
        }
    }
}

/// A connection bringing bytes at `bytesPerSecond`, its time going by as
/// they come.
private final class SlowLine {
    private let start: ContinuousClock.Instant
    private let bytesPerSecond: Double
    private var sent = 0

    init(from start: ContinuousClock.Instant, bytesPerSecond: Double) {
        self.start = start
        self.bytesPerSecond = bytesPerSecond
    }

    /// When it is, as far as the bytes sent tell.
    func now() -> ContinuousClock.Instant {
        start + .seconds(Double(sent) / bytesPerSecond)
    }

    /// `count` bytes, coming down it.
    func bytes(_ count: Int) -> Bytes { Bytes(line: self, count: count) }

    struct Bytes: AsyncSequence {
        let line: SlowLine
        let count: Int

        func makeAsyncIterator() -> Iterator { Iterator(line: line, left: count) }

        struct Iterator: AsyncIteratorProtocol {
            let line: SlowLine
            var left: Int

            mutating func next() async throws -> UInt8? {
                guard left > 0 else { return nil }
                left -= 1
                line.sent += 1
                return 0
            }
        }
    }
}
