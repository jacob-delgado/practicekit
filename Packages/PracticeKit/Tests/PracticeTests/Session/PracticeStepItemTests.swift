import Foundation
import Practice
import PracticeVocabulary
import Testing
import Theory

/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()

struct PracticeStepItemTests {
    private static let verse = SongFocus.Part(id: "verse-id", name: "Verse", seconds: 0...20)
    private static let fMajor = ScaleStep(Scale(key: PitchClass(5), type: .major), .number(3))
    private static let aMinor = ScaleStep(
        Scale(key: PitchClass(9), type: .minorPentatonic), .number(1))

    /// Each step, and what a goal on it names.
    static func steps() throws -> [(PracticeStep, PracticeItem?)] {
        let change = ChordChange(
            from: try #require(Chord(symbol: "G")), to: try #require(Chord(symbol: "C")))
        return [
            (.song(.whole(songA)), .song(songA)),
            (.song(.part(songA, verse)), .section(id: "verse-id")),
            (.partMissedMost(.part(songA, verse)), .section(id: "verse-id")),
            (.partMissedMost(.whole(songA)), .song(songA)),
            (.eyesClosed(.part(songA, verse)), .section(id: "verse-id")),
            (.coldRun(.whole(songA)), .song(songA)),
            (.coldRun(.part(songA, verse)), .section(id: "verse-id")),
            (.drill(.scale(.chosen(fMajor))), .scale(id: fMajor.id)),
            (.drill(.scale(.nextOnPath)), .scale(id: aMinor.id)),
            (.scaleFromMemory(.chosen(fMajor)), .scale(id: fMajor.id)),
            (.scaleFromMemory(.nextOnPath), .scale(id: aMinor.id)),
            (.drill(.changes(.pair(change))), .change(id: change.id)),
            (.drill(.warmUp), nil),
            (.review, .song(songB)),
        ]
    }

    @Test(arguments: try steps())
    func eachStepWorksOnItsItem(step: PracticeStep, expected: PracticeItem?) {
        // Act: A minor next on the path, and Song B to review
        let item = step.item(
            pathScale: Self.aMinor, review: ReviewTarget(song: songB, kind: .review))

        // Assert
        #expect(item == expected)
    }

    @Test func aColdRunAloneIsShownAsASongStep() {
        // Arrange
        let step = PracticeStep.coldRun(.whole(songA))

        // Act
        let kind = step.kind

        // Assert: the journal charts and counts its run as a song step's
        #expect(kind == .song)
        #expect(kind.chartsRuns && kind.startsWithColdRun)
        #expect(step.song == .whole(songA))
    }

    /// Each step, and the step of the method the journal keeps it as.
    static func methodSteps() throws -> [(PracticeStep, MethodStep)] {
        let change = ChordChange(
            from: try #require(Chord(symbol: "G")), to: try #require(Chord(symbol: "C")))
        return [
            (.tune, .tune), (.hearIt(.whole(songA)), .hearIt), (.coldRun(.whole(songA)), .coldRun),
            (.song(.part(songA, verse)), .song), (.putBackTogether(songA), .putBackTogether),
            (.partMissedMost(.whole(songA)), .partMissedMost), (.review, .review),
            (.eyesClosed(.whole(songA)), .eyesClosed), (.drill(.warmUp), .warmUp),
            (.drill(.scale(.chosen(fMajor))), .scale),
            (.scaleFromMemory(.nextOnPath), .scaleFromMemory),
            (.drill(.changes(.pair(change))), .chordChanges), (.rest, .rest),
        ]
    }

    @Test(arguments: try methodSteps())
    func eachStepIsKeptAsItsStepOfTheMethod(step: PracticeStep, expected: MethodStep) {
        // Act
        let kept = step.methodStep

        // Assert
        #expect(kept == expected)
    }
}
