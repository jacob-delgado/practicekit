import Practice
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// What the coach's dots count, said above them: the step's own stretch,
/// or what else the song plays.
struct CountHeadingTests {
    private static let chorus = SongFocus.Part(id: .chorus, name: "Chorus", seconds: 30...45)
    private static let onTheChorus = SongFocus.part(songA, chorus)
    private static let wholeSong = SongFocus.whole(songA)
    private static let chorusLooped = PlayedStretch.section(
        id: .chorus, name: "Chorus", loop: 30...45)
    private static let plainLoop = PlayedStretch.loop(LoopedPassage(seconds: 12...18, leeway: 2))

    @Test func aStepOnAPartPlayingTheWholeSongCountsForTheWholeSong() {
        // Act
        let countsFor = PlayedStretch.wholeSong.countsFor(inStepOf: .song, on: Self.onTheChorus)

        // Assert
        #expect(countsFor == "the whole song")
    }

    @Test func aStepOnAPartPlayingItsPartCountsForItsOwn() {
        // Act
        let countsFor = Self.chorusLooped.countsFor(inStepOf: .song, on: Self.onTheChorus)

        // Assert
        #expect(countsFor == nil)
    }

    @Test func aStepOnTheWholeSongPlayingASectionCountsForItAlone() {
        // Act
        let countsFor = Self.chorusLooped.countsFor(inStepOf: .song, on: Self.wholeSong)

        // Assert
        #expect(countsFor == "Chorus alone")
    }

    @Test func aLoopInAStepWhoseRunsAreChartedIsSaidToBeLeftOffProgress() {
        // Act
        let countsFor = Self.plainLoop.countsFor(inStepOf: .song, on: Self.wholeSong)
        let uncharted = Self.plainLoop.isUnchartedLoop(inStepOf: .song)

        // Assert
        #expect(countsFor == "a loop, which Progress doesn't show")
        #expect(uncharted)
    }

    @Test func aLoopHoldingTheStepsPartCountsForItsOwn() {
        // Arrange: a bar before the chorus to two bars after
        let around = PlayedStretch.loop(LoopedPassage(seconds: 28...49, leeway: 2))

        // Act
        let countsFor = around.countsFor(inStepOf: .song, on: Self.onTheChorus)
        let uncharted = around.isUnchartedLoop(inStepOf: .song)

        // Assert: its runs pass the step, though Progress charts none
        #expect(countsFor == nil)
        #expect(uncharted)
    }

    @Test func aLoopInsideTheStepsPartIsSaidToBeLeftOffProgress() {
        // Arrange: the chorus's middle bars
        let inside = PlayedStretch.loop(LoopedPassage(seconds: 34...40, leeway: 2))

        // Act
        let countsFor = inside.countsFor(inStepOf: .song, on: Self.onTheChorus)

        // Assert
        #expect(countsFor == "a loop, which Progress doesn't show")
    }

    @Test func aLoopInAReviewIsJustALoopAsNoReviewIsCharted() {
        // Act
        let countsFor = Self.plainLoop.countsFor(inStepOf: .review, on: Self.wholeSong)
        let uncharted = Self.plainLoop.isUnchartedLoop(inStepOf: .review)

        // Assert
        #expect(countsFor == "a loop")
        #expect(!uncharted)
    }

    @Test func aSectionIsNoUnchartedLoop() {
        // Act
        let uncharted = Self.chorusLooped.isUnchartedLoop(inStepOf: .song)

        // Assert
        #expect(!uncharted)
    }

    @Test func aStepThatPlaysNoSongCountsForItsOwn() {
        // Act
        let countsFor = Self.plainLoop.countsFor(inStepOf: .warmUp, on: nil)

        // Assert
        #expect(countsFor == nil)
    }

    @Test func rightAfterTheColdRunTheCountIsSaidToComeNext() {
        // Arrange
        var coach = RepCoach(for: .song(Self.wholeSong))
        coach.record(.clean)

        // Act
        let heading = coach.countHeading(countsFor: nil)

        // Assert
        #expect(heading == "Next: 5 clean in a row")
    }

    @Test func onceARepIsCountedItIsCleanInARow() {
        // Arrange
        var coach = RepCoach(for: .song(Self.wholeSong))
        coach.record(.clean)
        coach.record(.clean)

        // Act
        let heading = coach.countHeading(countsFor: nil)

        // Assert
        #expect(heading == "Clean in a row")
    }

    @Test func aCountForAnotherStretchSaysWhatFor() {
        // Arrange: right after the cold run, as well
        var coach = RepCoach(for: .song(Self.onTheChorus))
        coach.record(.clean)

        // Act
        let heading = coach.countHeading(countsFor: "the whole song")

        // Assert
        #expect(heading == "Clean in a row: the whole song")
    }

    @Test func oncePassedTheHeadingIsTheLineSayingSo() {
        // Arrange
        var coach = RepCoach(for: .drill(.warmUp))
        for _ in 1...5 { coach.record(.clean) }

        // Act
        let heading = coach.countHeading(countsFor: nil)

        // Assert
        #expect(coach.hasPassed)
        #expect(heading == nil)
    }
}
