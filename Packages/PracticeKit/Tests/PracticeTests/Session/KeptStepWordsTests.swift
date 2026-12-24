import Practice
import PracticeVocabulary
import Testing
import Theory

/// What a kept step worked on, in words, beside its name, as the journal
/// and a report show it.
struct KeptStepWordsTests {
    private static let fMajor = ScaleStep(Scale(key: PitchClass(5), type: .major), .number(3))

    /// A step, what it kept (its song's name, its part's, a catalog's
    /// id), and its words.
    struct Kept: Sendable, CustomTestStringConvertible {
        let step: MethodStep
        var song: String?
        var section: String?
        var itemID: String?
        let words: String?

        var testDescription: String { "\(step): \(words ?? "nothing more")" }
    }

    static let kept: [Kept] = [
        Kept(step: .song, song: "Song A", words: "Song A"),
        Kept(step: .song, song: "Song A", section: "Chorus", words: "Song A, Chorus"),
        Kept(step: .hearIt, song: "Song A", section: "Verse", words: "Song A, Verse"),
        Kept(step: .coldRun, song: "Song A", words: "Song A"),
        Kept(
            step: .eyesClosed, song: "Song A", section: "Chorus",
            words: "Song A, Chorus, without looking"),
        Kept(step: .putBackTogether, song: "Song A", words: "Song A, start to finish"),
        Kept(
            step: .partMissedMost, song: "Song A",
            words: "Song A, the part missed most that day"),
        Kept(step: .partMissedMost, song: "Song A", section: "Bridge", words: "Song A, Bridge"),
        Kept(step: .review, song: "Song B", words: "Song B"),
        Kept(step: .warmUp, itemID: WarmUp.spider.id, words: "Spider"),
        Kept(step: .scale, itemID: fMajor.id, words: fMajor.title),
        Kept(
            step: .scaleFromMemory, itemID: fMajor.id,
            words: "\(fMajor.title): from memory, then phrases"),
        Kept(step: .chordChanges, itemID: "G→Em", words: "G to Em"),
        Kept(step: .chordChanges, song: "Song A", words: "The song's chords"),
        Kept(step: .tune, words: nil),
        Kept(step: .rest, words: nil),
    ]

    @Test(arguments: kept)
    func aKeptStepSaysWhatItWorkedOn(_ kept: Kept) {
        // Act
        let detail = kept.step.detail(song: kept.song, section: kept.section, itemID: kept.itemID)

        // Assert
        #expect(detail == kept.words)
    }

    /// A kept step of `kind`, nothing marked or timed in it, that took
    /// `seconds`, pauses left out (nil where its time isn't kept), and
    /// what the journal says of it.
    struct NothingMarked: Sendable, CustomTestStringConvertible {
        let kind: StepKind
        let seconds: Double?
        let words: String

        var testDescription: String {
            "\(kind), \(seconds.map { "\($0) s" } ?? "time not kept"): \(words)"
        }
    }

    /// A step whose coach counts runs, left within a minute with none
    /// marked, wasn't played, as Session Saved says of a cold run not
    /// played: skipped, as for a song that couldn't play.
    @Test(arguments: [
        NothingMarked(kind: .warmUp, seconds: 0, words: "not played"),
        NothingMarked(kind: .song, seconds: 4, words: "not played"),
        NothingMarked(kind: .review, seconds: 59, words: "not played"),
        NothingMarked(kind: .chordChanges, seconds: 30, words: "not played"),
    ])
    func aStepThatCountsRunsLeftWithinAMinuteWasNotPlayed(_ step: NothingMarked) {
        // Act
        let line = step.kind.lineWithNothingMarked(inSeconds: step.seconds)

        // Assert
        #expect(line == step.words)
    }

    /// A step whose coach counts runs, kept a minute or more with none
    /// marked, says its minutes and that no run was marked, never "not
    /// played": a warm-up or a scale is often played without a mark.
    @Test(arguments: [
        NothingMarked(kind: .warmUp, seconds: 240, words: "4 min, no runs marked"),
        NothingMarked(kind: .scale, seconds: 60, words: "1 min, no runs marked"),
        NothingMarked(kind: .song, seconds: 150, words: "3 min, no runs marked"),
        NothingMarked(kind: .eyesClosed, seconds: 89, words: "1 min, no runs marked"),
    ])
    func aStepThatCountsRunsKeptAMinuteSaysItsMinutesWithNoRunsMarked(_ step: NothingMarked) {
        // Act
        let line = step.kind.lineWithNothingMarked(inSeconds: step.seconds)

        // Assert
        #expect(line == step.words)
    }

    /// A step whose coach counts runs, its time not kept (cut short by a
    /// stop, or passed through), says only that no run was marked.
    @Test(arguments: [StepKind.warmUp, .scale, .song, .chordChanges, .review, .eyesClosed])
    func aStepThatCountsRunsWithItsTimeNotKeptSaysNoRunsMarked(_ kind: StepKind) {
        // Act
        let line = kind.lineWithNothingMarked(inSeconds: nil)

        // Assert
        #expect(line == "no runs marked")
    }

    /// A listen or a break left within a minute was skipped, as Hear it
    /// first is when its song can't play; one of a minute or more, or
    /// whose time isn't kept, was done by being there.
    @Test(arguments: [
        NothingMarked(kind: .hearIt, seconds: 3, words: "skipped"),
        NothingMarked(kind: .rest, seconds: 59, words: "skipped"),
        NothingMarked(kind: .hearIt, seconds: 200, words: "done"),
        NothingMarked(kind: .rest, seconds: 60, words: "done"),
        NothingMarked(kind: .hearIt, seconds: nil, words: "done"),
    ])
    func aListenOrABreakIsSkippedWithinAMinuteElseDone(_ step: NothingMarked) {
        // Act
        let line = step.kind.lineWithNothingMarked(inSeconds: step.seconds)

        // Assert
        #expect(line == step.words)
    }

    /// Tune, never paced, is done whatever its time.
    @Test(arguments: [nil, 0, 300] as [Double?])
    func tuneIsDoneWhateverItsTime(_ seconds: Double?) {
        // Act
        let line = StepKind.tune.lineWithNothingMarked(inSeconds: seconds)

        // Assert
        #expect(line == "done")
    }

    /// A scale step that kept no scale, as one whose scale was changed
    /// after it had runs, says only that it was a scale step.
    @Test func aScaleStepWithNoScaleKeptSaysNoMore() {
        // Act
        let detail = MethodStep.scale.detail(song: nil, section: nil, itemID: nil)

        // Assert
        #expect(detail == nil)
    }
}
