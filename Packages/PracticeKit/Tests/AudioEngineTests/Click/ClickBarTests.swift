import AudioEngine
import PracticeVocabulary
import Testing

/// The song's click bar: its beats, where the accent falls, and how a
/// change of the song's tempo onto a waltz fits it and off one puts it
/// back.
struct ClickBarTests {
    @Test func aChangeOntoAWaltzFitsTheBarToThreeWithTheAccentOnTheFirstClick() {
        // Arrange: 4 a bar, the accent moved to the third click
        var bar = ClickBar(beats: 4, accentOffset: 2)

        // Act
        bar.follow(from: .asFound, to: .split(into: 3))

        // Assert
        #expect(bar.beats == 3)
        #expect(bar.accentPlace == 1)
    }

    @Test func aChangeOffTheWaltzPutsBackTheBarThereWas() {
        // Arrange: 4 a bar, the accent on the third click, fitted to a
        // waltz
        var bar = ClickBar(beats: 4, accentOffset: 2)
        bar.follow(from: .asFound, to: .split(into: 3))

        // Act: the change undone
        bar.follow(from: .split(into: 3), to: .asFound)

        // Assert
        #expect(bar.beats == 4)
        #expect(bar.accentPlace == 3)
    }

    /// The player keeps the bar a change onto a waltz fitted as the
    /// song's, then plays the song's bar, as read: the same bar.
    @Test func aWaltzKeptAsTheSongsBarStillGoesBackToTheBarThereWas() {
        // Arrange: 4 a bar, the accent on the third click, fitted to a
        // waltz and kept as the song's
        var bar = ClickBar(beats: 4, accentOffset: 2)
        bar.follow(from: .asFound, to: .split(into: 3))
        bar.adopt(bar.kept)

        // Act: the change undone
        bar.follow(from: .split(into: 3), to: .asFound)

        // Assert
        #expect(bar.beats == 4)
        #expect(bar.accentPlace == 3)
    }

    @Test func aBarAnotherWindowChoseIsPlayedAndStaysOffTheWaltz() {
        // Arrange: fitted to a waltz
        var bar = ClickBar(beats: 4)
        bar.follow(from: .asFound, to: .split(into: 3))

        // Act: 6 chosen in another window, then the change undone
        bar.adopt(SongBar(beats: 6, accentOffset: 1))
        let adopted = bar.kept
        bar.follow(from: .split(into: 3), to: .asFound)

        // Assert
        #expect(adopted == SongBar(beats: 6, accentOffset: 1))
        #expect(bar.beats == 6)
    }

    @Test func aBarChosenOnTheWaltzStaysWhenTheClickComesOffIt() {
        // Arrange: fitted to a waltz, then 6 chosen
        var bar = ClickBar(beats: 4)
        bar.follow(from: .asFound, to: .split(into: 3))
        bar.choose(beats: 6)

        // Act
        bar.follow(from: .split(into: 3), to: .asFound)

        // Assert
        #expect(bar.beats == 6)
    }

    @Test(arguments: [3, 6])
    func aWaltzKeepsABarOfThreeOrSix(beats: Int) {
        // Arrange: the accent moved
        var bar = ClickBar(beats: beats, accentOffset: 1)

        // Act
        bar.follow(from: .asFound, to: .split(into: 3))

        // Assert: as it was
        #expect(bar == ClickBar(beats: beats, accentOffset: 1))
    }

    @Test func aChangeThatKeepsTheGridLeavesTheBar() {
        // Arrange
        var bar = ClickBar(beats: 4, accentOffset: 1)

        // Act
        bar.follow(from: .thinned(every: 2), to: .thinned(every: 2))

        // Assert
        #expect(bar == ClickBar(beats: 4, accentOffset: 1))
    }

    @Test func theAccentStaysInAShorterBarAndReturnsWithTheLongerOne() {
        // Arrange: the accent on the fourth click of 4
        var bar = ClickBar(beats: 4, accentOffset: 3)

        // Act: 3 tried, then 4 again
        bar.choose(beats: 3)
        let inThree = bar.accentPlace
        bar.choose(beats: 4)

        // Assert: on the click the engine accents, then back where it was
        #expect(inThree == 1)
        #expect(bar.accentPlace == 4)
    }

    @Test func movingTheAccentGoesAroundTheBarFromWhereItFalls() {
        // Arrange: an accent saved past the end of a bar of 3, so on its
        // first click
        var bar = ClickBar(beats: 3, accentOffset: 3)

        // Act
        bar.moveAccent()
        let second = bar.accentPlace
        bar.moveAccent()
        bar.moveAccent()

        // Assert
        #expect(second == 2)
        #expect(bar.accentPlace == 1)
    }

    @Test(arguments: [(beats: 0, accentOffset: 0), (beats: -2, accentOffset: -1)])
    func aBarNoClickCanPlayIsFourWithTheAccentOnTheFirst(beats: Int, accentOffset: Int) {
        // Act: as a damaged or hand-edited file might hold
        let bar = ClickBar(beats: beats, accentOffset: accentOffset)

        // Assert
        #expect(bar.beats == 4)
        #expect(bar.accentPlace == 1)
    }

    /// For the beat lights: which beat of the bar a click is, the
    /// accented one the first.
    @Test(arguments: [(1, 0), (2, 1), (4, 3), (5, 0), (0, 3)])
    func aClicksBeatCountsFromTheAccent(click: Int, beat: Int) {
        // Arrange: the accent on the second click played
        let bar = ClickBar(beats: 4, accentOffset: 1)

        // Act & Assert
        #expect(bar.beat(ofClick: click) == beat)
    }
}
