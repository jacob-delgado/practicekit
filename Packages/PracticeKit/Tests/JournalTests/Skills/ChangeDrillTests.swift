import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// The song "Other" names in these tests.
private let otherSong = SongID()
/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()
/// The song "Song" names in these tests.
private let theSong = SongID()

@MainActor
struct ChangeDrillTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_000_000)

    @Test func aChangeKeepsItsLastAndBestMinute() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: otherSong, songA, songB, theSong)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act: 18, then 31, then 27 changes
        for (offset, count) in [18, 31, 27].enumerated() {
            try journal.recordChanges(
                count, of: "G→D", in: theSong, for: sam, at: Self.monday + Double(offset) * 86_400)
        }

        // Assert
        #expect(
            try journal.changeScores(in: theSong, for: sam)["G→D"]
                == ChangeScore(last: 27, best: 31)
        )
    }

    @Test func scoresBelongToOneSongAndOnePerson() async throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: otherSong, songA, songB, theSong)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.recordChanges(20, of: "G→D", in: theSong, for: sam, at: Self.monday)

        // Act
        let inOtherSong = try journal.changeScores(in: otherSong, for: sam)
        let otherPerson = try journal.changeScores(in: theSong, for: alex)
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert
        #expect(inOtherSong.isEmpty && otherPerson.isEmpty)
        #expect(try journal.rowCounts()["ChangeDrill"] == 0)
    }

    @Test func aSongsScoresLeaveOutAnotherSongsAndTwoChordsInNoSong() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: otherSong, songA, songB, theSong)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.recordChanges(31, of: "G→D", in: otherSong, for: sam, at: Self.monday)
        try journal.recordChanges(40, of: "G→D", in: nil, for: sam, at: Self.monday)

        // Act
        try journal.recordChanges(20, of: "G→D", in: theSong, for: sam, at: Self.monday)

        // Assert
        #expect(
            try journal.changeScores(in: theSong, for: sam) == [
                "G→D": ChangeScore(last: 20, best: 20)
            ])
        #expect(
            try journal.changeScores(in: nil, for: sam) == ["G→D": ChangeScore(last: 40, best: 40)])
    }

    @Test func eachChangeShowsItsMinutesOverTimeAcrossSongs() throws {
        // Arrange: G→D in two songs, C→G once, and Alex's minute
        let journal = try Journal.inMemory(knowing: otherSong, songA, songB, theSong)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let noon = Date(timeIntervalSince1970: 1_796_040_000)
        try journal.recordChanges(20, of: "G→D", in: songA, for: sam, at: noon)
        try journal.recordChanges(31, of: "G→D", in: songB, for: sam, at: noon + 86_400)
        try journal.recordChanges(15, of: "C→G", in: songA, for: sam, at: noon + 60)
        try journal.recordChanges(40, of: "G→D", in: songA, for: alex, at: noon)

        // Act
        let history = try journal.changeHistory(
            for: sam, in: DateInterval(start: noon - 1, duration: 7 * 86_400))

        // Assert: Sam's alone, oldest first
        #expect(
            history == [
                ChangeMinute(change: "G→D", count: 20, at: noon),
                ChangeMinute(change: "C→G", count: 15, at: noon + 60),
                ChangeMinute(change: "G→D", count: 31, at: noon + 86_400),
            ])
    }

    @Test func whetherSomeoneHadDrilledAChangeIsTheirsAloneAndBeforeTheMoment() throws {
        // Arrange: Sam's one minute, on Monday
        let journal = try Journal.inMemory(knowing: otherSong, songA, songB, theSong)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.recordChanges(20, of: "G→D", in: nil, for: sam, at: Self.monday)

        // Act
        let samAfter = try journal.hasDrilledAChange(for: sam, before: Self.monday + 1)
        let samBefore = try journal.hasDrilledAChange(for: sam, before: Self.monday)
        let alexAfter = try journal.hasDrilledAChange(for: alex, before: Self.monday + 1)

        // Assert
        #expect(samAfter)
        #expect(!samBefore)
        #expect(!alexAfter)
    }
}
