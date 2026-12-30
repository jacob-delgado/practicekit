import Practice
import PracticeVocabulary
import Testing

/// The song "Harbor Road" names in these tests.
private let harborRoad = SongID()

/// A part marked inside another, played in context: clean runs over the
/// section around it count for it.
struct PartInContextTests {
    @Test func fiveCleanOverTheSectionAroundAPartPassItsStep() {
        // Arrange: the bend's step
        let bendPart = SongFocus.part(
            harborRoad, .init(id: .riff, name: "Bend", seconds: 85...86.5))
        var coach = RepCoach(for: .song(bendPart))
        coach.record(.miss)

        // Act: five clean over the solo's last bars, which hold it
        for _ in 1...5 {
            coach.record(.clean, over: .section(id: .chorus2, name: "Solo end", loop: 78...92))
        }

        // Assert: played clean in context, the bend passes
        #expect(coach.hasPassed)
    }
}
