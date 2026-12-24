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

    /// A kept step with nothing played or timed in it, whose coach counts
    /// runs, wasn't played, as Session Saved says of a cold run not
    /// played: the step may have been skipped because its song couldn't
    /// play, and "done" would read as work done.
    @Test(arguments: [StepKind.warmUp, .scale, .song, .chordChanges, .review, .eyesClosed])
    func aStepThatCountsRunsWithNoneSaysNotPlayed(_ kind: StepKind) {
        // Act
        let line = kind.lineWithNothingPlayed

        // Assert
        #expect(line == "not played")
    }

    /// A kept step whose coach counts no runs (tuning, a listen, a break)
    /// was done by being there.
    @Test(arguments: [StepKind.tune, .hearIt, .rest])
    func aStepThatCountsNoRunsSaysDone(_ kind: StepKind) {
        // Act
        let line = kind.lineWithNothingPlayed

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
