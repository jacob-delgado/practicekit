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

    /// A kept step of `kind` planned for `planned` seconds, five minutes
    /// unless said, with no run marked in it, whose time is known to be
    /// `time`, and what the journal says of it.
    struct NothingMarked: Sendable, CustomTestStringConvertible {
        let kind: StepKind
        let time: KeptStepTime
        var planned: Double = 300
        let words: String

        var testDescription: String { "\(kind) of \(Int(planned)) s, \(time): \(words)" }
    }

    /// A step whose coach counts runs that took little with none marked,
    /// under a minute or under half its plan where that is less, paced or
    /// not, wasn't played, as Session Saved says of a cold run not played:
    /// skipped, as for a song that couldn't play.
    @Test(arguments: [
        NothingMarked(kind: .warmUp, time: .atMost(0), words: "not played"),
        NothingMarked(kind: .song, time: .atMost(4), words: "not played"),
        NothingMarked(kind: .review, time: .atMost(59), words: "not played"),
        NothingMarked(kind: .chordChanges, time: .paced(30), words: "not played"),
        NothingMarked(kind: .song, time: .paced(20), planned: 60, words: "not played"),
    ])
    func aStepThatCountsRunsLeftSoonWasNotPlayed(_ step: NothingMarked) {
        // Act
        let line = step.kind.lineWithNothingMarked(in: step.time, planned: step.planned)

        // Assert
        #expect(line == step.words)
    }

    /// A step whose coach counts runs, paced past that with none marked,
    /// says its minutes and that no run was marked, never "not played": a
    /// warm-up or a scale is often played without a mark, and a step of
    /// one minute played most of it was played.
    @Test(arguments: [
        NothingMarked(kind: .warmUp, time: .paced(240), words: "4 min, no runs marked"),
        NothingMarked(kind: .scale, time: .paced(60), words: "1 min, no runs marked"),
        NothingMarked(kind: .song, time: .paced(150), words: "3 min, no runs marked"),
        NothingMarked(kind: .eyesClosed, time: .paced(89), words: "1 min, no runs marked"),
        NothingMarked(
            kind: .eyesClosed, time: .paced(45), planned: 60, words: "1 min, no runs marked"),
        NothingMarked(kind: .song, time: .paced(50), planned: 60, words: "1 min, no runs marked"),
    ])
    func aStepThatCountsRunsPacedLongerSaysItsMinutesWithNoRunsMarked(_ step: NothingMarked) {
        // Act
        let line = step.kind.lineWithNothingMarked(in: step.time, planned: step.planned)

        // Assert
        #expect(line == step.words)
    }

    /// A step whose coach counts runs, not paced, claims no minutes past
    /// that bound or with no time known: its span holds its pauses and
    /// any steps between its visits. A song played 40 seconds, paused 10
    /// minutes, then stopped; a warm-up passed through either side of 6
    /// minutes of the song; the step the app crashed on.
    @Test(arguments: [
        NothingMarked(kind: .song, time: .atMost(640), words: "no runs marked"),
        NothingMarked(kind: .warmUp, time: .atMost(364), words: "no runs marked"),
        NothingMarked(kind: .scale, time: .atMost(60), words: "no runs marked"),
        NothingMarked(kind: .warmUp, time: .atMost(45), planned: 60, words: "no runs marked"),
        NothingMarked(kind: .song, time: .unknown, words: "no runs marked"),
    ])
    func aStepThatCountsRunsNotPacedSaysNoMinutes(_ step: NothingMarked) {
        // Act
        let line = step.kind.lineWithNothingMarked(in: step.time, planned: step.planned)

        // Assert
        #expect(line == step.words)
    }

    /// A listen or a break that took little, under a minute or under half
    /// its plan where that is less, paced or not, was skipped, as Hear it
    /// first is when its song can't play; one that took longer, or whose
    /// time isn't known, was done by being there. A one-minute Hear it
    /// first heard for 45 seconds was heard.
    @Test(arguments: [
        NothingMarked(kind: .hearIt, time: .atMost(3), words: "skipped"),
        NothingMarked(kind: .rest, time: .atMost(59), words: "skipped"),
        NothingMarked(kind: .rest, time: .atMost(40), words: "skipped"),
        NothingMarked(kind: .hearIt, time: .paced(20), planned: 60, words: "skipped"),
        NothingMarked(kind: .hearIt, time: .paced(200), words: "done"),
        NothingMarked(kind: .rest, time: .paced(60), words: "done"),
        NothingMarked(kind: .hearIt, time: .paced(45), planned: 60, words: "done"),
        NothingMarked(kind: .hearIt, time: .atMost(640), words: "done"),
        NothingMarked(kind: .rest, time: .unknown, words: "done"),
    ])
    func aListenOrABreakIsSkippedIfLeftSoonElseDone(_ step: NothingMarked) {
        // Act
        let line = step.kind.lineWithNothingMarked(in: step.time, planned: step.planned)

        // Assert
        #expect(line == step.words)
    }

    /// Tune, never paced, is done whatever its time.
    @Test(arguments: [.paced(300), .atMost(0), .unknown] as [KeptStepTime])
    func tuneIsDoneWhateverItsTime(_ time: KeptStepTime) {
        // Act
        let line = StepKind.tune.lineWithNothingMarked(in: time, planned: 0)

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
