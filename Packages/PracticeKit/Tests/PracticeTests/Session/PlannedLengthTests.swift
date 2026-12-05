import Practice
import Testing

struct PlannedLengthTests {
    @Test func nothingIsChosenAtFirst() {
        // Arrange
        let length = PlannedLength.unchosen

        // Act
        let minutes = length.minutes

        // Assert
        #expect(minutes == nil)
        #expect(!length.isOther)
    }

    @Test func otherStartsFromTheLengthAlreadyChosen() {
        // Arrange
        var length = PlannedLength.preset(45)

        // Act
        length.chooseOther()

        // Assert
        #expect(length == .other(45))
    }

    @Test func otherWithNothingChosenStartsAt25Minutes() {
        // Arrange
        var length = PlannedLength.unchosen

        // Act
        length.chooseOther()

        // Assert
        #expect(length == .other(25))
    }

    @Test(arguments: [(0, 5), (4, 5), (90, 90), (500, 180)])
    func otherMinutesStayInRange(asked: Int, kept: Int) {
        // Arrange
        var length = PlannedLength.unchosen

        // Act
        length.setOther(asked)

        // Assert
        #expect(length.minutes == kept)
    }
}
