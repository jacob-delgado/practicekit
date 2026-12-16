import Practice
import PracticeVocabulary
import Testing
import Theory

/// The song "Song A" names in these tests.
private let songA = SongID()

/// What Edit Plan's Add a Step offers: the method's steps and what was
/// chosen, as it was chosen.
struct PlanOfferTests {
    @Test func aChosenScaleAndPairAreOfferedAsChosen() throws {
        // Arrange: F major, position 3, and A to D, with no song
        let scale = ScaleStep(Scale(key: PitchClass(5), type: .major), .number(3))
        let change = ChordChange(
            from: Chord(root: PitchClass(9), quality: .major),
            to: Chord(root: PitchClass(2), quality: .major))
        var focus = PracticeFocus()
        try focus.choose(.scale(.chosen(scale)))
        try focus.choose(.changes(.pair(change)))

        // Act
        let offered = SessionPlan.steps(for: focus)

        // Assert
        #expect(offered.contains(.drill(.scale(.chosen(scale)))))
        #expect(!offered.contains(.drill(.scale(.nextOnPath))))
        #expect(offered.contains(.drill(.changes(.pair(change)))))
        #expect(offered.allSatisfy { $0.song == nil })
    }

    @Test func withASongItsStepsAreOfferedAndThePathScaleByDefault() {
        // Arrange
        let song = SongFocus.whole(songA)
        var focus = PracticeFocus()
        focus.choose(song)

        // Act
        let offered = SessionPlan.steps(for: focus)

        // Assert: no cold run of its own without the song's changes chosen
        #expect(offered.contains(.song(song)))
        #expect(offered.contains(.drill(.changes(.fromSong))))
        #expect(offered.contains(.drill(.scale(.nextOnPath))))
        #expect(!offered.contains(.coldRun(song)))
        #expect(offered.last == .rest)
    }

    @Test func withTheSongsOwnChangesItsColdRunIsOfferedBeforeTheSong() throws {
        // Arrange
        let song = SongFocus.whole(songA)
        var focus = PracticeFocus()
        focus.choose(song)
        try focus.choose(.changes(.fromSong))

        // Act
        let offered = SessionPlan.steps(for: focus)

        // Assert: a cold run removed from the plan can come back
        let coldRun = try #require(offered.firstIndex(of: .coldRun(song)))
        let reps = try #require(offered.firstIndex(of: .song(song)))
        #expect(coldRun < reps)
    }
}
