import Practice
import PracticeVocabulary
import Testing

/// The part of a song missed most today, for a long day's middle step.
struct PartMissedMostTests {
    private static let intro = SongFocus.Part(id: .intro, name: "Intro", seconds: 0...10)
    private static let verse = SongFocus.Part(id: .verse, name: "Verse", seconds: 10...30)
    private static let bridge = SongFocus.Part(id: .bridge, name: "Bridge", seconds: 30...45)
    private static let parts = [intro, verse, bridge]

    @Test func thePartWithTheMostMissesIsIt() throws {
        // Act
        let most = try #require(
            SongFocus.Part.missedMost(of: Self.parts, misses: [.verse: 2, .bridge: 3]))

        // Assert
        #expect(most.part == Self.bridge)
        #expect(most.misses == 3)
        #expect(!most.isTied)
    }

    @Test func aTieGoesToThePartFirstInTheSongAndSaysSo() throws {
        // Act
        let most = try #require(
            SongFocus.Part.missedMost(of: Self.parts, misses: [.bridge: 2, .verse: 2]))

        // Assert
        #expect(most.part == Self.verse)
        #expect(most.isTied)
    }

    @Test func partsOfOneNameCountTheirMissesTogether() throws {
        // Arrange: two choruses missed twice each, and a bridge three times
        let parts = SongFocus.Part.numbered([
            SongFocus.Part(id: .chorusA, name: "Chorus", seconds: 10...30),
            Self.bridge,
            SongFocus.Part(id: .chorusB, name: "Chorus", seconds: 45...65),
        ])

        // Act
        let most = try #require(
            SongFocus.Part.missedMost(
                of: parts, misses: [.chorusA: 1, .chorusB: 3, .bridge: 3]))

        // Assert: the choruses, at the one missed most
        #expect(most.name == "Chorus")
        #expect(most.misses == 4)
        #expect(most.part.id == .chorusB)
    }

    @Test func aTieBetweenNamesGoesToTheFirstInTheSong() throws {
        // Arrange: the choruses missed twice between them, the verse twice
        let parts = SongFocus.Part.numbered([
            SongFocus.Part(id: .chorusA, name: "Chorus", seconds: 0...10),
            Self.verse,
            SongFocus.Part(id: .chorusB, name: "Chorus", seconds: 30...45),
        ])

        // Act
        let most = try #require(
            SongFocus.Part.missedMost(
                of: parts, misses: [.chorusA: 1, .chorusB: 1, .verse: 2]))

        // Assert: the choruses, first in the song, at the first of them
        #expect(most.name == "Chorus")
        #expect(most.part.id == .chorusA)
        #expect(most.isTied)
    }

    @Test func aNumberedPartIsThePartItsNameAndPlaceSay() throws {
        // Arrange
        let numbered = SongFocus.Part.numbered([
            SongFocus.Part(id: .chorusA, name: "Chorus", seconds: 0...10),
            SongFocus.Part(id: .chorusB, name: "Chorus", seconds: 30...45),
        ])

        // Act
        let first = try #require(numbered.first)

        // Assert: the same part as one made from what a step keeps of it
        #expect(first == SongFocus.Part(id: .chorusA, name: "Chorus 1", seconds: 0...10))
    }

    @Test(arguments: [[:], [.intro: 0], [SectionID(): 4]] as [[SectionID: Int]])
    func withNoPartMissedThereIsNone(misses: [SectionID: Int]) {
        // Act & Assert: none missed, or only a part the song has no more
        #expect(SongFocus.Part.missedMost(of: Self.parts, misses: misses) == nil)
    }

    @Test func beforeTheColdRunNonePartMissedSaysTheColdRunComesFirst() {
        // Arrange: nothing played of the song today
        let coach = RepCoach(startsWithColdRun: true)

        // Act
        let said = SongFocus.Part.noneMissedSaid(by: coach)

        // Assert: no "no misses" nothing earned, and no choice before it
        #expect(
            said
                == "After the cold run, choose the part that gave you trouble, or play the whole "
                + "song.")
    }

    @Test func afterTheColdRunNonePartMissedSaysTheRunsDontShowWhere() {
        // Arrange: the cold run missed, over the whole song, which says no
        // part
        var coach = RepCoach(startsWithColdRun: true)
        coach.record(.miss)

        // Act
        let said = SongFocus.Part.noneMissedSaid(by: coach)

        // Assert: not "no misses" right after one
        #expect(
            said
                == "Today's runs don't show which part slipped: choose the part that gave you "
                + "trouble, or play the whole song.")
    }
}
