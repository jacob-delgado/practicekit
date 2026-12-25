import Coaching
import Foundation
import Journal
import Practice
import Testing

/// What a song's cold run asks for, how it is said, and what it did toward
/// playing the song alone.
struct ColdRunTests {
    private static let twoDaysAgo = Date(timeIntervalSince1970: 1_800_000_000)
    private static let yesterday = twoDaysAgo.addingTimeInterval(86_400)
    private static let today = yesterday.addingTimeInterval(86_400)

    @Test func aSongHeldUnderFullSpeedHasItsColdRunWhereItWasLeftOff() {
        // Arrange
        let song = SongPracticed(held: [DayTempo(day: Self.yesterday, bpm: 110)])

        // Act
        let leftOff = song.coldRunLeftOff(fullSpeedBPM: 120, on: Self.today)

        // Assert
        #expect(leftOff == LeftOff(bpm: 110, source: .heldLately))
    }

    @Test func aColdRunAfterFullSpeedWasHeldAsksForFullSpeedEvenAfterASlowerDay() {
        // Arrange: full speed two days ago, 110 yesterday
        let song = SongPracticed(held: [
            DayTempo(day: Self.twoDaysAgo, bpm: 120), DayTempo(day: Self.yesterday, bpm: 110),
        ])

        // Act
        let leftOff = song.coldRunLeftOff(fullSpeedBPM: 120, on: Self.today)

        // Assert
        #expect(leftOff == nil)
    }

    @Test func aSongOnlyPlayedHasNoTempoForItsColdRun() {
        // Arrange
        let song = SongPracticed(lastPlayed: DayTempo(day: Self.yesterday, bpm: 100))

        // Act
        let leftOff = song.coldRunLeftOff(fullSpeedBPM: 120, on: Self.today)

        // Assert: a cold run tests what holds
        #expect(leftOff == nil)
        #expect(song.leftOff(on: Self.today) == LeftOff(bpm: 100, source: .playedLately))
    }

    @Test func aTempoHeldLongerAgoThanTheRecentDaysIsNotWhereItWasLeftOff() {
        // Arrange: held at 110, 90 days before today, the day before the
        // recent days; played at 96 since
        let longAgo = Self.today.addingTimeInterval(-90 * 86_400)
        let song = SongPracticed(
            held: [DayTempo(day: longAgo, bpm: 110)],
            lastPlayed: DayTempo(day: Self.yesterday, bpm: 96))
        let played = HowPlayed(tempoBPM: 100, fullSpeedBPM: 120)

        // Act
        let coldRun = song.coldRunLeftOff(fullSpeedBPM: 120, on: Self.today)
        let slower = song.slowerThanLeftOff(played, on: Self.today)
        let leftOff = song.leftOff(on: Self.today)

        // Assert: the cold run asks for no tempo held then; the song was
        // left off where last played
        #expect(coldRun == nil)
        #expect(slower == nil)
        #expect(leftOff == LeftOff(bpm: 96, source: .playedLately))
    }

    /// 100 days ago it held 80, then tried 85: back after the break, the
    /// cold run asks for the last tempo held, and a slower run says it.
    @Test func afterABreakTheColdRunAsksForTheLastTempoHeld() throws {
        // Arrange
        let away = Self.today.addingTimeInterval(-100 * 86_400)
        let song = SongPracticed(
            held: [DayTempo(day: away, bpm: 80)], lastPlayed: DayTempo(day: away, bpm: 85))
        let played = HowPlayed(tempoBPM: 70, fullSpeedBPM: 100)

        // Act
        let coldRun = song.coldRunLeftOff(fullSpeedBPM: 100, on: Self.today)
        let slower = try #require(song.slowerThanLeftOff(played, on: Self.today))
        let said = FirstRunSaid(.miss, played: played, as: .coldRun, slower: slower)

        // Assert
        #expect(coldRun == LeftOff(bpm: 80, source: .heldBeforeABreak))
        #expect(
            said.line
                == "Cold run: not clean, at 70 of 100 BPM; the last tempo you held was 80 BPM. "
                + "Work back up from 70.")
    }

    @Test func aCleanColdRunSlowerThanWhereTheSongWasLeftOffSaysWhere() throws {
        // Arrange: held at full speed yesterday, its cold run at 95%, the
        // song's guitar off as the step set it up
        let song = SongPracticed(held: [DayTempo(day: Self.yesterday, bpm: 120)])
        let played = HowPlayed(tempoBPM: 114, fullSpeedBPM: 120, guitar: .silent)

        // Act
        let slower = try #require(song.slowerThanLeftOff(played, on: Self.today))
        let said = FirstRunSaid(.clean, played: played, as: .coldRun, slower: slower)

        // Assert
        #expect(
            said.line
                == "Cold run: clean at 114 of 120 BPM, with the song's guitar off; you left off "
                + "at 120 BPM. It didn't test that tempo: start your reps at 114, then 120.")
    }

    @Test func aMissedColdRunSlowerThanWhereTheSongWasLeftOffWorksBackUp() throws {
        // Arrange
        let song = SongPracticed(held: [DayTempo(day: Self.yesterday, bpm: 70)])
        let played = HowPlayed(tempoBPM: 64, fullSpeedBPM: 92)

        // Act
        let slower = try #require(song.slowerThanLeftOff(played, on: Self.today))
        let said = FirstRunSaid(.miss, played: played, as: .coldRun, slower: slower)

        // Assert
        #expect(said.said == "not clean, at 64 of 92 BPM; you left off at 70 BPM")
        #expect(said.line == "Cold run: \(said.said). Work back up from 64.")
    }

    @Test func aColdRunsLineAsPlayedLeavesOutWhereTheRepsGo() throws {
        // Arrange
        let song = SongPracticed(held: [DayTempo(day: Self.yesterday, bpm: 120)])
        let played = HowPlayed(tempoBPM: 114, fullSpeedBPM: 120)

        // Act
        let slower = try #require(song.slowerThanLeftOff(played, on: Self.today))
        let said = FirstRunSaid(.clean, played: played, as: .coldRun, slower: slower)

        // Assert: for a step that asks for no reps
        #expect(
            said.lineAsPlayed == "Cold run: clean at 114 of 120 BPM; you left off at 120 BPM")
    }

    @Test func aSlowerColdRunOfASongWhoseTempoIsEstimatedSaysAboutBothTempos() throws {
        // Arrange
        let song = SongPracticed(held: [DayTempo(day: Self.yesterday, bpm: 70)])
        let played = HowPlayed(tempoBPM: 64, fullSpeedBPM: 92, tempoCertainty: .estimated)

        // Act
        let slower = try #require(song.slowerThanLeftOff(played, on: Self.today))
        let said = FirstRunSaid(.miss, played: played, as: .coldRun, slower: slower)

        // Assert: one rule for both
        #expect(said.said == "not clean, at about 64 of 92 BPM; you left off at about 70 BPM")
    }

    @Test(arguments: [
        HowPlayed(tempoBPM: 120, fullSpeedBPM: 120),
        HowPlayed(tempoBPM: 100, fullSpeedBPM: 100),
        HowPlayed(
            tempoBPM: 100, fullSpeedBPM: 120,
            covering: .section(id: .chorus, name: "Chorus", loop: 30...45)),
        HowPlayed(tempoBPM: nil, fullSpeedBPM: nil),
    ])
    func aColdRunNotSlowerThanWhereTheSongWasLeftOffSaysNothingOfIt(_ played: HowPlayed) {
        // Arrange: left off at 110; at or past full speed, over a part, or
        // with no tempo, nothing is slower
        let song = SongPracticed(held: [DayTempo(day: Self.yesterday, bpm: 110)])

        // Act
        let slower = song.slowerThanLeftOff(played, on: Self.today)

        // Assert
        #expect(slower == nil)
    }

    @Test func aLaterSittingsFirstRunSaysHowItWasPlayed() {
        // Arrange
        let played = HowPlayed(tempoBPM: 72, fullSpeedBPM: 92)

        // Act
        let said = FirstRunSaid(.clean, played: played, as: .firstRun, slower: nil)

        // Assert
        #expect(said.line == "First run: clean at 72 of 92 BPM")
    }

    @Test func aColdRunPlayedAloneAtFullSpeedIsADayTowardPlayingTheSong() {
        // Arrange
        let played = HowPlayed(tempoBPM: 120, fullSpeedBPM: 120, guitar: .silent)

        // Act
        let first = ColdRunMilestone(
            cleanColdRun: played, at: .atFullSpeed(since: Self.twoDaysAgo, coldRunDays: 0),
            needed: 2)
        let last = ColdRunMilestone(
            cleanColdRun: played, at: .atFullSpeed(since: Self.twoDaysAgo, coldRunDays: 1),
            needed: 2)

        // Assert
        #expect(first == .day(1, of: 2))
        #expect(last == .songLearned(days: 2))
    }

    @Test(arguments: [
        (
            ColdRunMilestone.day(1, of: 2),
            "Day 1 of 2 counted. A clean cold run on another day, the first time you play it that "
                + "day, and you can play Harbor Road."
        ),
        (
            .day(1, of: 3),
            "Day 1 of 3 counted. Clean cold runs on 2 more days, each the first time you play it "
                + "that day, and you can play Harbor Road."
        ),
        (.songLearned(days: 2), "Day 2 of 2: you can play Harbor Road now."),
    ])
    func aCleanColdRunThatCountedSaysTheDayAndWhatIsLeft(milestone: ColdRunMilestone, said: String)
    {
        // Act
        let words = milestone.said(playing: "Harbor Road")

        // Assert
        #expect(words == said)
    }

    @Test(arguments: [
        (1, 2, "a clean cold run on another day, the first time you play it that day"),
        (2, 3, "clean cold runs on 2 more days, each the first time you play it that day"),
        (2, 2, "clean cold runs on 2 different days, each the first time you play it that day"),
    ])
    func theDaysLeftAreSaidWithTheDaysFirstPlay(days: Int, needed: Int, said: String) {
        // Act & Assert: as both the coach and Progress say them, "more" once
        // one counted
        #expect(ColdRunMilestone.stillToPlay(days: days, of: needed) == said)
    }

    @Test func aDayCountedIsSaidAsTheCoachSaysIt() {
        // Act & Assert: as both the coach and Progress say it
        #expect(ColdRunMilestone.counted(day: 1, of: 2) == "Day 1 of 2 counted.")
    }

    @Test func aColdRunWithKeyMovedIsntADayOfPlayingTheSongAlone() {
        // Arrange
        let played = HowPlayed(
            tempoBPM: 120, fullSpeedBPM: 120, guitar: .silent, keyShift: .up(1))

        // Act
        let milestone = ColdRunMilestone(
            cleanColdRun: played, at: .atFullSpeed(since: Self.twoDaysAgo, coldRunDays: 0),
            needed: 2)

        // Assert
        #expect(milestone == nil)
    }

    @Test func aColdRunBeforeTheSongHeldFullSpeedIsNoDayOfIt() {
        // Arrange
        let played = HowPlayed(tempoBPM: 120, fullSpeedBPM: 120, guitar: .silent)

        // Act
        let milestone = ColdRunMilestone(cleanColdRun: played, at: .belowFullSpeed, needed: 2)

        // Assert
        #expect(milestone == nil)
    }
}
