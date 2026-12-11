import AudioEngine
import Testing

struct LoopMarkerTests {
    @Test func startThenEndMakesALoop() throws {
        // Arrange
        var marker = LoopMarker.none
        marker.markStart(at: 10)

        // Act
        let start = try marker.markEnd(at: 18)

        // Assert
        #expect(start == 10)
        #expect(marker == .looping(10...18))
    }

    @Test func aStartMarkedIsReadUntilItsEnd() {
        // Arrange
        var marker = LoopMarker.none

        // Act
        marker.markStart(at: 12)

        // Assert
        #expect(marker.markedStart == 12)
    }

    @Test func aLoopHasNoStartWaiting() throws {
        // Arrange
        var marker = LoopMarker.startMarked(10)

        // Act
        try marker.markEnd(at: 18)

        // Assert
        #expect(marker.markedStart == nil)
    }

    @Test func anEndWithNoStartLoopsFromTheBeginning() throws {
        // Arrange
        var marker = LoopMarker.none

        // Act
        try marker.markEnd(at: 4)

        // Assert
        #expect(marker.range == 0...4)
    }

    /// ] at or before the start marked: said, naming the start, so the
    /// person learns where to press it.
    @Test(arguments: [6.0, 10])
    func anEndNotAfterTheStartIsRefusedNamingTheStart(at seconds: Double) {
        // Arrange
        var marker = LoopMarker.startMarked(10)

        // Act & Assert
        #expect(throws: LoopMarker.EndNotAfterStart(start: 10)) {
            try marker.markEnd(at: seconds)
        }
        #expect(marker == .startMarked(10))
    }

    @Test func aNewStartInsideALoopMovesItsStart() {
        // Arrange
        var marker = LoopMarker.looping(10...20)

        // Act
        marker.markStart(at: 14)

        // Assert
        #expect(marker == .looping(14...20))
    }

    @Test func aNewStartAfterALoopWaitsForANewEnd() {
        // Arrange
        var marker = LoopMarker.looping(10...20)

        // Act
        marker.markStart(at: 25)

        // Assert
        #expect(marker == .startMarked(25))
        #expect(marker.range == nil)
    }

    @Test func aNewEndKeepsTheLoopsStart() throws {
        // Arrange
        var marker = LoopMarker.looping(10...20)

        // Act
        try marker.markEnd(at: 30)

        // Assert
        #expect(marker.range == 10...30)
    }

    /// Clear Loop, and Cancel beside a start marked, leave nothing waiting
    /// for ].
    @Test func clearingDropsAStartMarked() {
        // Arrange
        var marker = LoopMarker.startMarked(10)

        // Act
        marker.set(nil)

        // Assert
        #expect(marker == .none)
    }

    @Test func aLoopsEdgesMoveByTheStep() {
        // Arrange: looping 4 to 8 seconds of a 60-second song
        var marker = LoopMarker.none
        marker.set(4...8)

        // Act: start half a second earlier, end half a second later
        marker.nudge(.start, by: -0.5, songLength: 60)
        marker.nudge(.end, by: 0.5, songLength: 60)

        // Assert
        #expect(marker.range == 3.5...8.5)
    }

    @Test func aNudgedLoopStaysInTheSongAndOpen() {
        // Arrange
        var marker = LoopMarker.none
        marker.set(0.2...59.8)

        // Act: past both ends, then the end onto the start
        marker.nudge(.start, by: -1, songLength: 60)
        marker.nudge(.end, by: 1, songLength: 60)
        let inSong = marker.range
        marker.nudge(.end, by: -100, songLength: 60)

        // Assert: never before 0 or past 60, and never shorter than 0.1 s
        #expect(inSong == 0...60)
        #expect(marker.range == 0...0.1)
    }

    @Test func nudgingWithoutALoopDoesNothing() {
        // Arrange
        var marker = LoopMarker.startMarked(5)

        // Act
        marker.nudge(.start, by: 1, songLength: 60)

        // Assert
        #expect(marker == .startMarked(5))
    }
}
