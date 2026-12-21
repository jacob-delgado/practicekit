import Practice
import PracticeVocabulary
import Testing

struct ReviewPartTests {
    private static let parts = [
        SongFocus.Part(id: .verse, name: "Verse", seconds: 10...40),
        SongFocus.Part(id: .chorus, name: "Chorus", seconds: 40...65),
        SongFocus.Part(id: .bridge, name: "Bridge", seconds: 95...120),
    ]

    @Test func thePartTheLastRunSlippedInComesBack() throws {
        // Act
        let review = try #require(
            ReviewPart(among: Self.parts, lastSlippedID: .bridge, lastPlayedID: .verse))

        // Assert
        #expect(review == ReviewPart(part: Self.parts[2], reason: .slippedLastTime))
    }

    @Test func aPartPlayedWithoutASlipHandsOnToTheNext() throws {
        // Act
        let review = try #require(
            ReviewPart(among: Self.parts, lastSlippedID: nil, lastPlayedID: .verse))

        // Assert
        #expect(review == ReviewPart(part: Self.parts[1], reason: .after(Self.parts[0])))
    }

    @Test func afterTheLastPartComesTheFirstAgain() throws {
        // Act
        let review = try #require(
            ReviewPart(among: Self.parts, lastSlippedID: nil, lastPlayedID: .bridge))

        // Assert
        #expect(review == ReviewPart(part: Self.parts[0], reason: .after(Self.parts[2])))
    }

    @Test(arguments: [nil, .outro] as [SectionID?])
    func withNoPartPlayedLastTimeItStartsAtTheFirst(lastPlayedID: SectionID?) throws {
        // Act
        let review = try #require(
            ReviewPart(among: Self.parts, lastSlippedID: .outro, lastPlayedID: lastPlayedID))

        // Assert
        #expect(review == ReviewPart(part: Self.parts[0], reason: .first))
    }

    @Test func aSongWithNoPartsHasNoneToPlay() {
        // Act
        let review = ReviewPart(among: [], lastSlippedID: nil, lastPlayedID: nil)

        // Assert
        #expect(review == nil)
    }

    @Test func partsOfTheSameNameAreNumberedInTheSongsOrder() {
        // Arrange
        let parts =
            Self.parts + [SongFocus.Part(id: .chorus2, name: "Chorus", seconds: 120...145)]

        // Act
        let numbered = SongFocus.Part.numbered(parts)

        // Assert
        #expect(numbered.map(\.name) == ["Verse", "Chorus 1", "Bridge", "Chorus 2"])
        #expect(numbered.map(\.id) == parts.map(\.id))
        #expect(numbered.map(\.seconds) == parts.map(\.seconds))
    }

    @Test(arguments: [(ReviewTarget.Kind.review, 1.0), (.playThrough, 0.75)])
    func aRunThroughPlaysAtFullSpeedOrWhereItWasLeftOff(
        kind: ReviewTarget.Kind, speed: Double
    ) {
        // Act
        let played = kind.runSpeed(leftOffBPM: 69, fullSpeedBPM: 92)

        // Assert
        #expect(played == speed)
    }

    @Test(arguments: [(Int?.none, Int?.some(92)), (69, nil), (0, 92)])
    func aPlayThroughWithATempoUnknownPlaysAtFullSpeed(leftOffBPM: Int?, fullSpeedBPM: Int?) {
        // Act
        let played = ReviewTarget.Kind.playThrough.runSpeed(
            leftOffBPM: leftOffBPM, fullSpeedBPM: fullSpeedBPM)

        // Assert
        #expect(played == 1)
    }

    @Test func aPlayThroughLeftOffPastFullSpeedPlaysAtFullSpeed() {
        // Act: left off at 100, the song's full speed 92
        let played = ReviewTarget.Kind.playThrough.runSpeed(leftOffBPM: 100, fullSpeedBPM: 92)
        let tempo = ReviewTarget.Kind.playThrough.runTempoBPM(leftOffBPM: 100, fullSpeedBPM: 92)

        // Assert: never faster than the recording
        #expect(played == 1)
        #expect(tempo == 92)
    }

    @Test(arguments: [
        (ReviewTarget.Kind.review, Int?.some(69), Int?.some(92), Int?.none),
        (.playThrough, 69, 92, 69), (.playThrough, 69, nil, 69), (.playThrough, nil, 92, nil),
    ])
    func aRunThroughsTempoIsWhereAPlayThroughWasLeftOff(
        kind: ReviewTarget.Kind, leftOffBPM: Int?, fullSpeedBPM: Int?, tempoBPM: Int?
    ) {
        // Act
        let tempo = kind.runTempoBPM(leftOffBPM: leftOffBPM, fullSpeedBPM: fullSpeedBPM)

        // Assert
        #expect(tempo == tempoBPM)
    }
}

/// A review plays one part only when its step can't hold the whole song.
struct ReviewPartInTimeTests {
    private static let verse = SongFocus.Part(id: .verse, name: "Verse", seconds: 0...30)
    private static let chorus = SongFocus.Part(id: .chorus, name: "Chorus", seconds: 30...70)

    /// A song 70 seconds long at its full speed of 120 BPM, left off at
    /// `leftOffBPM`, never reviewed.
    private static func song(leftOffAt leftOffBPM: Int? = nil) -> ReviewSong {
        ReviewSong(
            seconds: 70, fullSpeedBPM: 120, leftOffBPM: leftOffBPM, lastSlippedPartID: nil,
            lastPlayedPartID: nil)
    }

    @Test func aStepShorterThanTheSongAndItsSetUpPlaysItsFirstPart() {
        // Act: two minutes, where the song and its set-up take three
        let review = ReviewPart(
            of: Self.song(), among: [Self.verse, Self.chorus], reviewedAs: .review, inMinutes: 2)

        // Assert
        #expect(review == ReviewPart(part: Self.verse, reason: .first))
    }

    @Test func aStepWithTheMinutesTheSongTakesPlaysItWhole() {
        // Act
        let review = ReviewPart(
            of: Self.song(), among: [Self.verse, Self.chorus], reviewedAs: .review, inMinutes: 3)

        // Assert
        #expect(review == nil)
    }

    @Test func aPlayThroughWhereItWasLeftOffTakesLongerThanAtFullSpeed() {
        // Act: at half speed, the song takes three minutes, and four with
        // its set-up
        let playThrough = ReviewPart(
            of: Self.song(leftOffAt: 60), among: [Self.verse, Self.chorus],
            reviewedAs: .playThrough, inMinutes: 3)
        let review = ReviewPart(
            of: Self.song(leftOffAt: 60), among: [Self.verse, Self.chorus],
            reviewedAs: .review, inMinutes: 3)

        // Assert: a review plays at full speed, wherever it was left off
        #expect(playThrough == ReviewPart(part: Self.verse, reason: .first))
        #expect(review == nil)
    }

    @Test func aSongWithNoPartsMarkedPlaysWholeHoweverShortTheStep() {
        // Act
        let review = ReviewPart(of: Self.song(), among: [], reviewedAs: .review, inMinutes: 1)

        // Assert
        #expect(review == nil)
    }
}
