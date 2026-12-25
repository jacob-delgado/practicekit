import Coaching
import Foundation
import Journal
import Practice
import PracticeVocabulary
import Theory

/// How the first run went: the day's cold run, or a later sitting's, at
/// the tempo kept, and the song each step plays.
extension SessionModel {
    /// The day's cold run, or, after it, this session's first run.
    var firstRun: Rep? { run.namedFirstRunStep.flatMap { run.coaches[$0].firstRun } }

    /// How `firstRun` went, as played: "clean at 72 of 92 BPM, with the
    /// song's guitar off"; nil before it is played.
    var firstRunSaid: String? { run.namedFirstRunStep.flatMap { firstRunSaid(inStep: $0)?.said } }

    /// What the cold run asks for (``ColdRunPrompt``): "Cold run first:
    /// play Harbor Road once, before practicing it.", or on a step on the
    /// chorus, whose cold run is the chorus's, the chorus and where its
    /// loop comes into it; where it can't count toward playing the song
    /// alone, the tempo it was left off at, and that a miss is normal.
    var coldRunPrompt: String {
        let song = songName ?? "the song"
        let loop = stepSong?.part.map(partLoop(over:))
        guard coldRunDay == nil else { return ColdRunPrompt.toCount(song: song, over: loop) }
        return ColdRunPrompt.toPractice(song: song, over: loop, leftOff: coldRunLeftOff)
    }

    /// Where the song was left off, for its cold run of the whole song to
    /// its tracks (``SongPracticed/coldRunLeftOff(fullSpeedBPM:on:calendar:)``);
    /// nil on a part, to the click, or once the cold run is played.
    var coldRunLeftOff: LeftOff? {
        guard coach.awaitsColdRun, !stepPlaysWithClick, case .whole = stepSong,
            let fullSpeed = sessionSongFullSpeedBPM
        else { return nil }
        return songBefore.coldRunLeftOff(fullSpeedBPM: fullSpeed, on: record.startedAt)
    }

    /// How the step's first run went, as played, once played
    /// (``FirstRunSaid/line``): "Cold run: clean at 72 of 92 BPM", or a
    /// later sitting's "First run: …"; for a cold run slower than where the
    /// song was left off, where to go from there, unless the step asks for
    /// no runs (``asksForRuns``).
    var stepFirstRunLine: String? {
        if let runThroughLine { return runThroughLine }
        guard let said = firstRunSaid(inStep: run.index) else { return nil }
        return asksForRuns ? said.line : said.lineAsPlayed
    }

    /// The tempo the step's first run played at, when the song's tempo is
    /// known.
    var stepFirstRunBPM: Int? { howFirstRunPlayed(inStep: run.index).tempoBPM }

    /// How the step's first run was played.
    var stepFirstRunPlayed: HowPlayed { howFirstRunPlayed(inStep: run.index) }

    /// How the first run of step `step` went, once played: for a cold run
    /// of the whole song, against where the song was left off.
    private func firstRunSaid(inStep step: Int) -> FirstRunSaid? {
        let coach = run.coaches[step]
        guard let first = coach.firstRun else { return nil }
        let played = howFirstRunPlayed(inStep: step)
        guard coach.coldRun != nil else {
            let firstRun: FirstRunSaid.Run = kinds[step] == .review ? .onceThrough : .firstRun
            return FirstRunSaid(first, played: played, as: firstRun, slower: nil)
        }
        guard case .whole = song(ofStep: step) else {
            return FirstRunSaid(first, played: played, as: .coldRun, slower: nil)
        }
        return FirstRunSaid(
            first, played: played, as: .coldRun,
            slower: songBefore.slowerThanLeftOff(played, on: record.startedAt))
    }

    /// How the first run of step `step` was played, at the tempo its rep
    /// reads as now: its share of its song's full speed, corrected since
    /// or not, so the coach and Session Saved say the tempo the journal
    /// shows; and to the session's song, "about" it only while its tempo
    /// is still estimated, not confirmed since.
    private func howFirstRunPlayed(inStep step: Int) -> HowPlayed {
        guard let first = firstRuns[step] else { return HowPlayed() }
        var played = first.played
        // A rep not saved yet says the tempo as it was played.
        if let rep = record.orderedSteps[step].orderedReps.first(where: { $0.playedAt == first.at }
        ),
            let fullSpeed = rep.songTempo?.fullSpeedBPM
        {
            played.tempoBPM = rep.tempoBPM
            played.fullSpeedBPM = fullSpeed
        }
        if song(ofStep: step)?.song == songID, played.backing == .song {
            played.tempoCertainty = sessionSongTempoCertainty
        }
        return played
    }

    /// The song step `index` plays: a song step's, or the song a review is
    /// of.
    func song(ofStep index: Int) -> SongFocus? {
        if case .review = steps[index], let review = reviews[index] {
            return .whole(review.song)
        }
        return steps[index].song
    }
}

/// What the coach makes of how the song plays: the dots' count, what the
/// heading says they count, whether a plain loop can be saved as a
/// section, and whether the cold run due would be over a loop.
extension SessionModel {
    /// Clean in a row now, for the coach's dots: none while the song plays
    /// over another stretch than the step's last run, as the next run
    /// starts the count again.
    var streak: Int {
        run.coach.streak(over: run.step.kind.playsSong ? songPlaying.covering : nil)
    }

    /// Whether the day's cold run, asked for next in a step on the whole
    /// song, would be played over a loop: not the whole song, so not its
    /// cold run, and no later run today can be.
    var coldRunIsOverALoop: Bool {
        guard run.coach.awaitsColdRun, case .whole = stepSong else { return false }
        return songPlaying.covering != .wholeSong
    }

    /// Why the run the step asks for can't be played as set up: a cold run
    /// or a run through of the whole song, over a loop. Nil otherwise, and
    /// for a run through of one part, which a loop plays.
    var wholeRunLoopWarning: String? {
        if coldRunIsOverALoop { return "Today's cold run is the whole song: clear the loop first." }
        guard run.runThrough?.phase == .awaitingRun, reviewPart == nil,
            case .whole = stepSong, songPlaying.covering != .wholeSong
        else { return nil }
        return "This run is the whole song: clear the loop first."
    }

    /// Whether a step whose runs are charted plays a loop that isn't one
    /// of the song's sections: its runs count here but aren't charted,
    /// until the loop is saved as a section.
    var playsAPlainLoop: Bool { songPlaying.covering.isUnchartedLoop(inStepOf: run.step.kind) }

    /// What the dots count (``RepCoach/countHeading(countsFor:)``): what
    /// for while the song plays another stretch than the step's own
    /// (``PlayedStretch/countsFor(inStepOf:on:)``), and that the count
    /// comes next right after the cold run.
    var countHeading: String? {
        coach.countHeading(
            countsFor: songPlaying.covering.countsFor(inStepOf: run.step.kind, on: stepSong))
    }
}

/// What the step's first run asks for, and whether the day's cold run can
/// count toward playing the song alone.
extension SessionModel {
    /// What a first run after the day's cold run asks for: a step on a
    /// part plays the part from where the loop it sets starts
    /// (``PartLoop``): the bar before it, or the song's start.
    var firstRunPrompt: String {
        let counts = "It counts toward \(coach.target) clean in a row."
        guard let part = run.step.step.song?.part else {
            return "First run: play it once, straight through. \(counts)"
        }
        return
            "First run: play the \(part.name) once, \(partLoop(over: part).comesInSaid). \(counts)"
    }

    /// The loop over `part` the step's player sets (``PartLoop``); before
    /// one shows, over bars of a typical length.
    func partLoop(over part: SongFocus.Part) -> PartLoop {
        stepPlayer?.partLoop(over: part)
            ?? PartLoop(over: part, barSeconds: PartLoop.typicalBarSeconds, songSeconds: nil)
    }

    /// How far the song was past full speed as the session started, by
    /// its full speed as last shown; nil until it shows one.
    var fullSpeedStage: FullSpeedStage? {
        guard let fullSpeed = sessionSongFullSpeedBPM else { return nil }
        return FullSpeedStage(
            held: songBefore.held, coldRuns: songBefore.coldRuns, fullSpeedBPM: fullSpeed,
            coldRunDaysNeeded: rules.coldRunDaysToPass)
    }

    /// Before the song's first cold run that can count toward playing it
    /// alone, why it can (``ColdRunDay/why(playing:)``). What a
    /// miss does is said after one, not before. Nil otherwise.
    var coldRunWhy: String? {
        coldRunDay?.why(playing: songName ?? "the song")
    }

    /// Before the day's cold run of the whole song, once the song holds
    /// full speed, which of the days that pass it today can be.
    var coldRunDay: ColdRunDay? {
        guard coach.awaitsColdRun, !stepPlaysWithClick, case .whole = stepSong,
            let fullSpeed = sessionSongFullSpeedBPM
        else { return nil }
        return ColdRunDay(
            held: songBefore.held, coldRuns: songBefore.coldRuns, fullSpeedBPM: fullSpeed,
            needed: rules.coldRunDaysToPass)
    }

    /// Which day today's cold run can be, said with how the step set the
    /// song up, as with the guitar brought back it can't be one: "Day 2 of
    /// 2: clean today and you can play Harbor Road. Day 1 was Dec 9." Nil
    /// before the song's first, whose reason (``coldRunWhy``) says it.
    var coldRunDaySaid: String? {
        guard let day = coldRunDay, !day.isFirst else { return nil }
        return day.said(playing: songName ?? "the song")
    }

    /// Whether the run can be recorded for the teacher: a cold run that
    /// can count, on `player` playing the step's song, set up as it counts
    /// (full speed, the song's guitar off, in its own key). A beginner
    /// grades their own Clean generously, and the claim that the song is
    /// learned rests on it.
    func canRecordTheRun(on player: PlayerModel) -> Bool {
        guard case .firstRun = coachStage else { return false }
        return coldRunDay != nil && player.song.id == stepSong?.song
            && player.isSetUpForTheTest
    }

    /// After a cold run that could count, played alone at full speed, and
    /// missed: what the miss does and how to play the reps
    /// (``ColdRunMissed``), the reps only while the step asks for runs
    /// (``asksForRuns``). Nil otherwise.
    var coldRunMissedLine: String? {
        guard let step = run.coaches.firstIndex(where: { $0.coldRun != nil }),
            step == run.index, run.coaches[step].coldRun == .miss,
            case .whole = song(ofStep: step),
            let missed = ColdRunMissed(
                missedColdRun: howFirstRunPlayed(inStep: step), at: fullSpeedStage,
                needed: rules.coldRunDaysToPass)
        else { return nil }
        return asksForRuns ? missed.said : missed.daysSaid
    }
}

/// What a run in a step was of, for the summary.
extension SessionModel {
    /// What step `index` works on: its song, or the part of it, for a step
    /// that plays it ("Harbor Road", "Harbor Road, Chorus"), else its item
    /// ("C to G"); nil for a step on nothing in particular.
    func itemName(ofStep index: Int) -> String? {
        guard case .eyesClosed(let focus) = steps[index], let songName else {
            return details[index]
        }
        // Not "Harbor Road, without looking", its detail, before a colon.
        return focus.part.map { "\(songName), \($0.name)" } ?? songName
    }

    /// `bpm` in step `index`, against the full speed of the session's
    /// song in a step on it: "80 of 92 BPM", "about 80 of 92 BPM" while its
    /// tempo is estimated; "80 BPM" in a step on something else, another
    /// song's review among them, "about" as its first run was played.
    func tempo(_ bpm: Int, ofStep index: Int) -> String {
        let onTheSong = kinds[index].chartsRuns && song(ofStep: index)?.song == songID
        guard onTheSong else {
            let certainty = howFirstRunPlayed(inStep: index).tempoCertainty
            return Rep.tempo(bpm, fullSpeedBPM: nil, certainty: certainty)
        }
        return Rep.tempo(
            bpm, fullSpeedBPM: sessionSongFullSpeedBPM, certainty: sessionSongTempoCertainty)
    }
}

extension SessionModel {
    /// What this session's cold run did toward playing the song alone,
    /// once it held full speed: clean at full speed or past it, with the
    /// song's guitar off, in the band's key, a day of those the method
    /// asks for, or the last;
    /// nil for a cold run that didn't count, or none.
    var coldRunMilestone: ColdRunMilestone? {
        guard let step = run.coaches.firstIndex(where: { $0.coldRun != nil }),
            run.coaches[step].coldRun == .clean, case .whole = song(ofStep: step)
        else { return nil }
        return ColdRunMilestone(
            cleanColdRun: howFirstRunPlayed(inStep: step), at: fullSpeedStage,
            needed: rules.coldRunDaysToPass)
    }

    /// The cold run's milestone, said as the coach says it under the run.
    var coldRunMilestoneSaid: String? {
        coldRunMilestone?.said(playing: songName ?? "the song")
    }
}

extension SongPracticed {
    /// This practice of a song, with how its reviews went, `reviews`.
    func with(_ reviews: SongReviews) -> SongPracticed {
        var practiced = self
        practiced.reviewsStoppedInARow = reviews.stoppedInARow
        practiced.lastSlippedPartID = reviews.latest?.slippedIn?.id
        practiced.lastReviewedPartID = reviews.latest?.part?.id
        return practiced
    }
}

/// A step's first run as it was played, and when.
struct FirstRun {
    let played: HowPlayed
    let at: Date
}

/// Whether the step asks for runs and shows its count: one rule the
/// coach and the bar both read, so the two never disagree.
extension SessionModel {
    /// Whether the step asks for runs now: not while its song can't play
    /// (``stepSongBlocksRuns``), when Return takes none and the song's
    /// page says what to do instead. Whatever asks for a run shows only
    /// while it does: the prompts to play one (the cold or first run, a
    /// run through, a run once more), the count, the coach's and the
    /// bar's, a review's loop over where it slipped and its set-up, the
    /// part missed most to work on with its loop and Choose Part, and the
    /// advice that ends a run's line (where to start the reps, how to
    /// play them, the rest of a passed step). What was played stays: how
    /// each run went, a pass made, and the days a missed cold run starts
    /// over.
    var asksForRuns: Bool { !stepSongBlocksRuns }

    /// Whether the step's count of clean in a row shows, in the coach and
    /// on the bar alike: where a run marked goes toward it
    /// (``CoachStage/countsCleanInARow``), while the step asks for runs.
    var showsCleanInARow: Bool { asksForRuns && coachStage.countsCleanInARow }
}
