import Practice
import Testing

/// How far a chart with too little to draw is from drawing.
struct SoFarTests {
    @Test func belowTheFloorSaysHowFarThereIsToGo() {
        // Arrange
        let soFar = SoFar(1, of: 3)

        // Act
        let said = soFar.said("sessions")

        // Assert
        #expect(said == "1 of 3 sessions so far")
        #expect(!soFar.isEnough)
    }

    @Test(arguments: [(3, 3), (4, 3)])
    func atOrPastTheFloorIsEnough(count: Int, needed: Int) {
        // Act & Assert
        #expect(SoFar(count, of: needed).isEnough)
    }
}
