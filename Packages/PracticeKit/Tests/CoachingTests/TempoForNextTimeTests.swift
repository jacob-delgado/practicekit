import Coaching
import Foundation
import Journal
import Practice
import PracticeVocabulary
import Testing

/// The song "Song Parts" names in these tests.
private let songParts = SongID()

/// Where a step's pass leaves the song's tempo, and what the session's
/// rating suggests for next time.
struct TempoForNextTimeTests {
    private static let today = Date(timeIntervalSince1970: 1_800_000_000)
    private static let chorus = TempoLine(song: songParts, sectionID: .chorus)
    private static let hardBar = TempoLine(song: songParts, sectionID: .hardBar)
    private static let wholeSong = TempoLine(song: songParts, sectionID: nil)

    @Test func aPartsStepPassedOnTheWholeSongStepsFromTheWholeSongsLine() throws {
        // Arrange: today's runs held the whole song at 114, none the chorus
        let held = HeldTempoLines(
            songs: [songParts: [DayTempo(day: Self.today, bpm: 114)]], sections: [:])

        // Act
        let pass = try #require(StepPass(ofStepOn: Self.chorus, in: held))

        // Assert
        #expect(pass == StepPass(line: Self.wholeSong, bpm: 114))
    }

    @Test func aPartsStepPassedOnItsPartStepsFromThePartsLine() throws {
        // Arrange: the chorus held at 100 today, the whole song at 90
        let held = HeldTempoLines(
            songs: [songParts: [DayTempo(day: Self.today, bpm: 90)]],
            sections: [
                songParts: [
                    SectionTempos(
                        id: .chorus, name: "Chorus", days: [DayTempo(day: Self.today, bpm: 100)])
                ]
            ])

        // Act
        let pass = try #require(StepPass(ofStepOn: Self.chorus, in: held))

        // Assert
        #expect(pass == StepPass(line: Self.chorus, bpm: 100))
    }

    @Test func aPartPassedOnTheSectionAroundItStepsFromThatSectionsLine() throws {
        // Arrange: a step on the hard bar inside the chorus, and Progress
        // charting the chorus held at 96 today, the whole song at 90
        let hardBar = SongFocus.Part(id: .hardBar, name: "Hard bar", seconds: 36...38)
        var coach = RepCoach(for: .song(.part(songParts, hardBar)))
        coach.record(.miss)
        let held = HeldTempoLines(
            songs: [songParts: [DayTempo(day: Self.today, bpm: 90)]],
            sections: [
                songParts: [
                    SectionTempos(
                        id: .chorus, name: "Chorus", days: [DayTempo(day: Self.today, bpm: 96)])
                ]
            ])

        // Act: five clean over the chorus
        let chorus = PlayedStretch.section(id: .chorus, name: "Chorus", loop: 30...45)
        for _ in 1...5 { coach.record(.clean, over: chorus) }
        let pass = StepPass(ofStepOn: Self.hardBar, around: [Self.chorus], in: held)

        // Assert: passed, and the tempo for next time from the chorus's line
        #expect(coach.hasPassed)
        #expect(pass == StepPass(line: Self.chorus, bpm: 96))
    }

    @Test func aStepWithNothingHeldHasNoPass() {
        // Act
        let pass = StepPass(ofStepOn: Self.chorus, in: HeldTempoLines(songs: [:], sections: [:]))

        // Assert
        #expect(pass == nil)
    }

    /// A session on a song at 120 BPM, its song step at `bpm`, its runs
    /// `runs`, the song `stage` as it started.
    private static func session(
        at bpm: Int, runs: [PracticeProgress.Rep] = [], stage: FullSpeedStage = .belowFullSpeed,
        coldRun: ColdRunMilestone? = nil
    ) -> TempoForNextTime {
        TempoForNextTime(
            songTempoBPM: bpm, songRuns: runs, fullSpeedBPM: 120, stage: stage, coldRun: coldRun,
            rules: PracticeRules())
    }

    private static func run(
        _ isClean: Bool, at bpm: Int, cold: Bool = false
    )
        -> PracticeProgress.Rep
    {
        PracticeProgress.Rep(
            isClean: isClean, isColdRun: cold, tempo: .song(speed: Double(bpm) / 120),
            songTempo: SongTempo(foundBPM: 120))
    }

    @Test func tooHardStartsATenthOfFullSpeedSlower() {
        // Arrange: the cold run and three clean at full speed, not passed
        let session = Self.session(
            at: 120,
            runs: [Self.run(true, at: 120, cold: true)]
                + (1...3).map { _ in
                    Self.run(true, at: 120)
                })

        // Act
        let said = session.said(after: .tooHard)

        // Assert
        #expect(said == "Next time, start at 108 BPM.")
    }

    @Test func tooHardAfterComingDownStartsAtTheCleanRunNotASecondStepDown() {
        // Arrange: missed at 100, then clean at 90, the step at 100
        let session = Self.session(
            at: 100, runs: [Self.run(false, at: 100), Self.run(true, at: 90)])

        // Act
        let said = session.said(after: .tooHard)

        // Assert
        #expect(said == "Next time, start at 90 BPM.")
    }

    @Test(arguments: [PracticeSession.Feeling.aboutRight, .tooEasy])
    func underFullSpeedItStaysAsPassesOnDaysMoveItUp(_ feeling: PracticeSession.Feeling) {
        // Act
        let said = Self.session(at: 100).said(after: feeling)

        // Assert
        #expect(
            said
                == "Next time, stay at 100 BPM: 5 clean in a row there on 2 different days moves it up."
        )
    }

    @Test func atFullSpeedNotYetHeldItStaysThere() {
        // Act
        let said = Self.session(at: 120).said(after: .aboutRight)

        // Assert
        #expect(
            said
                == "Next time, stay at full speed: 5 clean in a row there, then a clean cold run "
                + "with the song's guitar off on 2 different days.")
    }

    @Test func atFullSpeedHeldWhatsLeftIsTheColdRun() {
        // Act
        let said = Self.session(at: 120, stage: .atFullSpeed(since: Self.today, coldRunDays: 0))
            .said(after: .aboutRight)

        // Assert
        #expect(
            said
                == "Next time, stay at full speed: what's left is the cold run with the song's guitar off."
        )
    }

    @Test func theLastColdRunNeededLeavesOnlyKeepingIt() {
        // Act
        let said = Self.session(
            at: 120, stage: .atFullSpeed(since: Self.today, coldRunDays: 1),
            coldRun: .songLearned(days: 2)
        ).said(after: .aboutRight)

        // Assert
        #expect(said == "Next time, play it at full speed every so often so it stays.")
    }
}
