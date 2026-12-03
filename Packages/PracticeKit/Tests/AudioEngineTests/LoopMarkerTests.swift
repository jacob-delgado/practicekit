import AudioEngine
import Testing

struct LoopMarkerTests {
    @Test func startThenEndMakesALoop() {
        // Arrange
        var marker = LoopMarker.none
        marker.markStart(at: 10)

        // Act
        let start = marker.markEnd(at: 18)

        // Assert
        #expect(start == 10)
        #expect(marker == .looping(10...18))
    }

    @Test func anEndWithNoStartLoopsFromTheBeginning() {
        // Arrange
        var marker = LoopMarker.none

        // Act
        marker.markEnd(at: 4)

        // Assert
        #expect(marker.range == 0...4)
    }

    @Test func anEndBeforeTheStartChangesNothing() {
        // Arrange
        var marker = LoopMarker.startMarked(10)

        // Act
        let start = marker.markEnd(at: 6)

        // Assert
        #expect(start == nil)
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

    @Test func aNewEndKeepsTheLoopsStart() {
        // Arrange
        var marker = LoopMarker.looping(10...20)

        // Act
        marker.markEnd(at: 30)

        // Assert
        #expect(marker.range == 10...30)
    }
}
