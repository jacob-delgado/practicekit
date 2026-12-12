import AudioEngine
import Testing

/// Which click the song's click last played at a frame, for the beat
/// lights: the same clicks as heard.
struct BeatListTests {
    private static let beats = BeatList(frames: [0, 1_000, 2_000, 3_000, 4_000])

    @Test(arguments: [(2_500, 2), (3_000, 3), (0, 0)] as [(Int, Int?)])
    func everyBeatFoundClickedCountsFromTheFirst(frame: Int, click: Int?) {
        // Act & Assert
        #expect(Self.beats.lastClick(atOrBefore: frame, grid: .asFound) == click)
    }

    @Test func beforeTheFirstClickThereIsNone() {
        // Act & Assert
        #expect(Self.beats.lastClick(atOrBefore: -1, grid: .asFound) == nil)
        #expect(Self.beats.lastClick(atOrBefore: 500, grid: .thinned(every: 2, from: 1)) == nil)
    }

    @Test(arguments: [(2_500, 0), (3_000, 1), (4_999, 1)] as [(Int, Int?)])
    func everyOtherBeatCountsTheBeatsClicked(frame: Int, click: Int?) {
        // Act & Assert: beats 1 and 3 clicked
        #expect(
            Self.beats.lastClick(atOrBefore: frame, grid: .thinned(every: 2, from: 1)) == click)
    }

    @Test(arguments: [(1_600, 3), (1_499, 2), (500, 1)] as [(Int, Int?)])
    func aBeatSplitInTwoCountsBothHalves(frame: Int, click: Int?) {
        // Act & Assert
        #expect(Self.beats.lastClick(atOrBefore: frame, grid: .split(into: 2)) == click)
    }

    /// The click keeps the list's last gap past its end, as paused at a
    /// song's end: the lights count on with it.
    @Test(arguments: [(4_999, 4), (5_000, 5), (7_200, 7)] as [(Int, Int?)])
    func pastTheListsLastBeatItCountsOnAtItsLastGap(frame: Int, click: Int?) {
        // Act & Assert
        #expect(Self.beats.lastClick(atOrBefore: frame, grid: .asFound) == click)
    }

    @Test func pastTheListsLastBeatASplitBeatCountsBothHalves() {
        // Act & Assert: beat 4's second half, at 4,500
        #expect(Self.beats.lastClick(atOrBefore: 4_600, grid: .split(into: 2)) == 9)
    }

    @Test func pastTheLastBeatFoundItCountsOnAsTheClickPlays() {
        // Arrange
        let beats = BeatList(frames: [0, 1_000, 2_000], continuingTo: 10_000)

        // Act & Assert
        #expect(beats.lastClick(atOrBefore: 5_500, grid: .asFound) == 5)
    }
}
