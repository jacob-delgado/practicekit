import Tabs
import Testing

struct TabTests {
    private static func tab(_ bars: [Tab.Bar]) -> Tab {
        Tab(title: "", part: "", tuning: Tab.standard, tempo: 120, bars: bars)
    }

    @Test func barsWithoutRepeatsArePlayedOnceInOrder() {
        // Act & Assert
        #expect(Self.tab([.init(), .init(), .init()]).playedBars == [0, 1, 2])
    }

    @Test func aRepeatIsPlayedTwice() {
        // Arrange: | 0 |: 1 | 2 :| 3 |
        let tab = Self.tab([
            .init(), .init(startsRepeat: true), .init(endsRepeat: 2), .init(),
        ])

        // Act & Assert
        #expect(tab.playedBars == [0, 1, 2, 1, 2, 3])
    }

    @Test func aRepeatFromTheStartNeedsNoStartMark() {
        // Arrange: | 0 | 1 :| 2 |, played three times
        let tab = Self.tab([.init(), .init(endsRepeat: 3), .init()])

        // Act & Assert
        #expect(tab.playedBars == [0, 1, 0, 1, 0, 1, 2])
    }

    @Test func firstAndSecondEndingsAreTakenInTurn() {
        // Arrange: |: 0 | 1. 1 :| 2. 2 | 3 |
        let tab = Self.tab([
            .init(startsRepeat: true), .init(endsRepeat: 2, endings: [1]), .init(endings: [2]),
            .init(),
        ])

        // Act & Assert
        #expect(tab.playedBars == [0, 1, 0, 2, 3])
    }

    @Test func twoRepeatsOneAfterAnother() {
        // Arrange: |: 0 :|: 1 | 1. 2 :| 2. 3 |
        let tab = Self.tab([
            .init(startsRepeat: true, endsRepeat: 2), .init(startsRepeat: true),
            .init(endsRepeat: 2, endings: [1]), .init(endings: [2]),
        ])

        // Act & Assert
        #expect(tab.playedBars == [0, 0, 1, 2, 1, 3])
    }

    @Test(arguments: [(4, 4, 4.0), (3, 4, 3.0), (6, 8, 3.0), (2, 2, 4.0)])
    func aBarsLengthIsInQuarterNotes(beats: Int, unit: Int, quarters: Double) {
        // Act & Assert
        #expect(Tab.Bar(beats: beats, beatUnit: unit).length == quarters)
    }
}
