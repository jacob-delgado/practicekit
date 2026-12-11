import AudioEngine
import Testing

struct TakeCaptureTests {
    @Test func anAnchorFollowsTheSongForwardAtItsSpeed() {
        // Arrange: song frame 44,100 heard at host second 10, half speed
        let anchor = TakeAnchor(hostSeconds: 10, source: 44_100, speed: 0.5, sampleRate: 44_100)

        // Act
        let later = anchor.source(atHost: 12)
        let earlier = anchor.source(atHost: 9)

        // Assert: two seconds at half speed is one second of song
        #expect(later == 88_200)
        #expect(earlier == 22_050)
    }

    @Test func aTakeIsPlacedWhereTheSongWasHeardAllowingForBothLatencies() {
        // Arrange: frame 0 heard at host second 100; the guitar's first
        // sample reached the app at 100.5, after 10 ms out and 5 ms in
        let anchor = TakeAnchor(hostSeconds: 100, source: 0, speed: 1, sampleRate: 48_000)

        // Act
        let start = TakeAnchor.sourceStart(
            capturedAt: 100.5, inputLatency: 0.005, outputLatency: 0.010, anchor: anchor)

        // Assert: what was heard at 100.485
        #expect(start == 23_280)
    }

    @Test func aRingGivesBackWhatWasWrittenInOrder() {
        // Arrange
        let ring = SampleRing(capacity: 8)

        // Act: write 5, read them, write 5 more (wrapping round), read
        var read = [Float]()
        var wrote = ring.write([1, 2, 3, 4, 5])
        ring.read { read += $0 }
        wrote += ring.write([6, 7, 8, 9, 10])
        ring.read { read += $0 }

        // Assert
        #expect(wrote == 10)
        #expect(read == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
    }

    @Test func aReaderSkippingToWhereTheWriterNotedReadsOnlyWhatCameAfter() {
        // Arrange: written before a restart, never read; then the writer
        // notes where it is and writes on
        let ring = SampleRing(capacity: 8)
        ring.write([1, 2, 3])
        let fresh = ring.writtenCount
        ring.write([4, 5])

        // Act
        ring.skip(to: fresh)
        var read = [Float]()
        ring.read { read += $0 }

        // Assert
        #expect(read == [4, 5])
    }

    @Test func aFullRingDropsWhatDoesNotFitAndSaysSo() {
        // Arrange
        let ring = SampleRing(capacity: 4)

        // Act
        let wrote = ring.write([1, 2, 3, 4, 5, 6])
        var read = [Float]()
        ring.read { read += $0 }

        // Assert: nothing overwritten; the overflow is counted
        #expect(wrote == 4)
        #expect(read == [1, 2, 3, 4])
        #expect(ring.dropped == 2)
    }
}
