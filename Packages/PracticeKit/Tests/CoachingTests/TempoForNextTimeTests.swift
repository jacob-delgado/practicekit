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
        // Arrange: the step's runs held the whole song at 114, none the
        // chorus
        let held = HeldTempoLines(
            songs: [songParts: [DayTempo(day: Self.today, bpm: 114)]], sections: [:])

        // Act
        let pass = try #require(StepPass(passedOver: .wholeSong, of: songParts, in: held))

        // Assert
        #expect(pass == StepPass(line: Self.wholeSong, bpm: 114))
    }

    @Test func aPartsStepPassedOnItsPartStepsFromThePartsLine() throws {
        // Arrange: the chorus held at 100, the whole song at 90
        let held = Self.held(chorusBPM: 100, wholeSongBPM: 90)

        // Act
        let pass = try #require(
            StepPass(
                passedOver: .section(id: .chorus, name: "Chorus", loop: 30...45), of: songParts,
                in: held))

        // Assert
        #expect(pass == StepPass(line: Self.chorus, bpm: 100))
    }

    @Test func aPartPassedOnTheSectionAroundItStepsFromThatSectionsLine() throws {
        // Arrange: a step on the hard bar inside the chorus, and Progress
        // charting the chorus held at 96, the whole song at 90
        let hardBar = SongFocus.Part(id: .hardBar, name: "Hard bar", seconds: 36...38)
        var coach = RepCoach(for: .song(.part(songParts, hardBar)))
        coach.record(.miss)
        let held = Self.held(chorusBPM: 96, wholeSongBPM: 90)

        // Act: five clean over the chorus
        let chorus = PlayedStretch.section(id: .chorus, name: "Chorus", loop: 30...45)
        for _ in 1...5 { coach.record(.clean, over: chorus) }
        let passedOver = try #require(coach.passedOver)
        let pass = StepPass(passedOver: passedOver, of: songParts, in: held)

        // Assert: passed, and the tempo for next time from the chorus's line
        #expect(coach.hasPassed)
        #expect(pass == StepPass(line: Self.chorus, bpm: 96))
    }

    @Test func aPartAcrossASectionsStartPassedOnItsLoopWidenedStepsFromItsLine() throws {
        // Arrange: a step on the way into the chorus, from the verse's last
        // bars; the chorus held at 96, the whole song at 90
        let wayIn = SongFocus.Part(id: .hardBar, name: "Way in", seconds: 28...32)
        var coach = RepCoach(for: .song(.part(songParts, wayIn)))
        coach.record(.miss)
        let held = Self.held(chorusBPM: 96, wholeSongBPM: 90)

        // Act: five clean over the chorus, its loop widened back to 0:26
        let widened = PlayedStretch.section(id: .chorus, name: "Chorus", loop: 26...45)
        for _ in 1...5 { coach.record(.clean, over: widened) }
        let passedOver = try #require(coach.passedOver)
        let pass = StepPass(passedOver: passedOver, of: songParts, in: held)

        // Assert: from the chorus's line, where Progress charts those runs
        #expect(pass == StepPass(line: Self.chorus, bpm: 96))
    }

    @Test func aPassOnAPlainLoopHasNoLineToStepFrom() {
        // Arrange: the chorus held at 96, the whole song at 90
        let held = Self.held(chorusBPM: 96, wholeSongBPM: 90)
        let loop = PlayedStretch.loop(LoopedPassage(seconds: 35...39, leeway: 2))

        // Act
        let pass = StepPass(passedOver: loop, of: songParts, in: held)

        // Assert: no line charts a plain loop's runs
        #expect(pass == nil)
    }

    @MainActor
    @Test func aStepPassedOnTheSecondOfTwoLinesStepsFromItsOwnRunsThere() throws {
        // Arrange: a session whose chorus step held the chorus at 85 and
        // the whole song at 75, then a step on the hard bar inside it
        let journal = try Journal(storage: .inMemory)
        try journal.begin(
            FoundSong(
                id: songParts, title: "Song Parts", recordingSeconds: 180, stemsID: UUID(),
                foundTempoBPM: 100))
        try journal.finish(songParts)
        try journal.setSections(
            SongSections([
                SongSection(id: .chorus, name: "Chorus", start: 30, end: 45),
                SongSection(id: .hardBar, name: "Hard bar", start: 36, end: 38),
            ]), of: songParts)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        let session = try journal.startSession(
            for: ana, song: songParts, steps: [(.song, 10), (.song, 10)], at: Self.today)
        let (chorusStep, hardBarStep) = (session.orderedSteps[0], session.orderedSteps[1])
        let chorusRuns =
            Array(repeating: (RepCoverage.section(id: .chorus, name: "Chorus"), 85), count: 5)
            + Array(repeating: (RepCoverage.wholeSong, 75), count: 5)
        for (index, (covering, bpm)) in chorusRuns.enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(speed: Double(bpm) / 100),
                covering: covering, in: chorusStep, at: Self.today + Double(index))
        }
        let hardBar = SongFocus.Part(id: .hardBar, name: "Hard bar", seconds: 36...38)
        var coach = RepCoach(for: .song(.part(songParts, hardBar)))
        coach.record(.miss)

        // Act: the hard bar's step passes on the whole song at 70
        for index in 1...5 {
            coach.record(.clean, over: .wholeSong)
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(speed: 0.7), in: hardBarStep,
                at: Self.today + Double(10 + index))
        }
        let passedOver = try #require(coach.passedOver)
        let held = journal.heldTempoLines(of: hardBarStep, inARow: 5)
        let pass = StepPass(passedOver: passedOver, of: songParts, in: held)

        // Assert: the whole song at 70, as this step held it, never the
        // chorus step's lines
        #expect(passedOver == .wholeSong)
        #expect(pass == StepPass(line: Self.wholeSong, bpm: 70))
    }

    @Test func aStepWithNothingHeldHasNoPass() {
        // Act
        let pass = StepPass(
            passedOver: .wholeSong, of: songParts, in: HeldTempoLines(songs: [:], sections: [:]))

        // Assert
        #expect(pass == nil)
    }

    /// Lines holding the chorus at `chorusBPM` today, and the whole song
    /// at `wholeSongBPM`.
    private static func held(chorusBPM: Int, wholeSongBPM: Int) -> HeldTempoLines {
        HeldTempoLines(
            songs: [songParts: [DayTempo(day: today, bpm: wholeSongBPM)]],
            sections: [
                songParts: [
                    SectionTempos(
                        id: .chorus, name: "Chorus", days: [DayTempo(day: today, bpm: chorusBPM)])
                ]
            ])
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
