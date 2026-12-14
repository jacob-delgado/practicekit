import Coaching
import Foundation
import Journal
import Practice
import SongTempo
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
    /// play Harbor Road once, before practicing it.", or "the Chorus of
    /// Harbor Road" on a step on the chorus, whose cold run is the
    /// chorus's; where it can't count toward playing the song alone, the
    /// tempo it was left off at, and that a miss is normal.
    var coldRunPrompt: String {
        let (song, part) = (songName ?? "the song", stepSong?.part)
        guard coldRunDay == nil else { return ColdRunPrompt.toCount(song: song, part: part) }
        return ColdRunPrompt.toPractice(song: song, part: part, leftOffBPM: coldRunLeftOffBPM)
    }

    /// Where the song was left off, for its cold run of the whole song to
    /// its tracks (``SongPracticed/coldRunBPM(fullSpeedBPM:)``); nil on a
    /// part, to the click, or once the cold run is played.
    var coldRunLeftOffBPM: Int? {
        guard coach.awaitsColdRun, !stepPlaysWithClick, case .whole = stepSong,
            let fullSpeed = sessionSongFullSpeedBPM
        else { return nil }
        return songBefore.coldRunBPM(fullSpeedBPM: fullSpeed)
    }

    /// How the step's first run went, as played, once played
    /// (``FirstRunSaid/line``): "Cold run: clean at 72 of 92 BPM", or a
    /// later sitting's "First run: …"; for a cold run slower than where the
    /// song was left off, where to go from there.
    var stepFirstRunLine: String? {
        if let runThroughLine { return runThroughLine }
        return firstRunSaid(inStep: run.index)?.line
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
            first, played: played, as: .coldRun, slower: songBefore.slowerThanLeftOff(played))
    }

    /// How the first run of step `step` was played, at the tempo the
    /// journal keeps its rep at now: moved with its song's tempo since, as
    /// the journal moved the rep, so the coach and Session Saved say the
    /// tempo that is kept.
    private func howFirstRunPlayed(inStep step: Int) -> HowPlayed {
        guard let first = firstRuns[step] else { return HowPlayed() }
        let path = song(ofStep: step)?.path
        var played = first.played
        played.tempoBPM = corrector.tempo(played.tempoBPM, ofSong: path, playedAt: first.at)
        played.fullSpeedBPM = corrector.tempo(
            played.fullSpeedBPM, ofSong: path, playedAt: first.at)
        return played
    }

    /// The song step `index` plays: a song step's, or the song a review is
    /// of.
    func song(ofStep index: Int) -> SongFocus? {
        if case .review = steps[index], let review = reviews[index] {
            return .whole(path: review.path)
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

/// Whether the day's cold run can count toward playing the song alone.
extension SessionModel {
    /// What a first run after the day's cold run asks for: a step on a
    /// part plays the part, and on the part missed most from where the
    /// loop it sets starts (``PartLoop``): the bar before it, or the
    /// song's start.
    var firstRunPrompt: String {
        let counts = "It counts toward \(coach.target) clean in a row."
        guard let part = run.step.step.song?.part else {
            return "First run: play it once, straight through. \(counts)"
        }
        guard case .partMissedMost = run.step.step else {
            return "First run: play the \(part.name) once. \(counts)"
        }
        let loop =
            stepPlayer?.partLoop(over: part)
            ?? PartLoop(over: part, barSeconds: 0, songSeconds: nil)
        return "First run: play the \(part.name) once, \(loop.from). \(counts)"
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
    /// alone, why it can (``ColdRunDay/why(playing:cleanToPass:)``). What a
    /// miss does is said after one, not before. Nil otherwise.
    var coldRunWhy: String? {
        coldRunDay?.why(playing: songName ?? "the song", cleanToPass: rules.cleanToPass)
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
        return coldRunDay != nil && player.song.relativePath == stepSong?.path
            && player.isSetUpForTheTest
    }

    /// Sets the song up for the day's cold run that can count, once the
    /// step on it is on and the player shows the song: full speed, in the
    /// band's key, its guitar off. Once a step, so the guitar kept on stays
    /// on, coming back to the step.
    func setUpTheColdRunIfDue() {
        guard coldRunDay != nil, let player = stepPlayer, player.songPath == stepSong?.path,
            stepSetUps.takeColdRun(onStep: run.index)
        else { return }
        player.setUpForTheTest(looping: nil)
        forgetPlayed(on: player)
    }

    /// After a cold run that could count, played alone at full speed, and
    /// missed: what the miss does, where a day had counted, "That starts
    /// the 2 days over: next time can be day 1.", and how to play the
    /// reps, the tempo and the guitar named, as the next cold run will be
    /// played. Nil otherwise.
    var coldRunMissedLine: String? {
        guard let step = run.coaches.firstIndex(where: { $0.coldRun != nil }),
            step == run.index, run.coaches[step].coldRun == .miss,
            case .whole = song(ofStep: step), case .atFullSpeed(_, let days) = fullSpeedStage
        else { return nil }
        let played = howFirstRunPlayed(inStep: step)
        guard played.triesAlone, let fullSpeed = played.fullSpeedBPM else { return nil }
        let reps =
            "Play your reps at full speed (\(fullSpeed) BPM) with the song's guitar still off, "
            + "as the next cold run will be."
        guard days > 0 else { return reps }
        return "That starts the \(rules.coldRunDaysToPass) days over: next time can be day 1. "
            + reps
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
    /// song in a step on it: "80 of 92 BPM"; "80 BPM" in a step on
    /// something else, another song's review among them.
    func tempo(_ bpm: Int, ofStep index: Int) -> String {
        let onTheSong = kinds[index].chartsRuns && song(ofStep: index)?.path == songPath
        return Rep.tempo(bpm, fullSpeedBPM: onTheSong ? sessionSongFullSpeedBPM : nil)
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
}

extension SongPracticed {
    /// What `person` practiced of the song at `path` before `date`, held
    /// for `inARow` clean runs.
    @MainActor
    init(
        of path: String, for person: Person, in journal: Journal, before date: Date, inARow: Int
    ) throws {
        let ever = DateInterval(start: .distantPast, end: date)
        self.init(
            held: try journal.heldTempoLines(for: person, in: ever, inARow: inARow).songs[path]
                ?? [],
            coldRuns: try journal.coldRuns(for: person, in: ever)[path] ?? [],
            // Oldest first, so the last with a tempo is the latest.
            lastTempoBPM: try journal.sessions(for: person, in: ever)
                .filter { $0.songPath == path }.compactMap(\.songTempoBPM).last)
    }

    /// This practice of the song at `path`, with how `person`'s reviews
    /// of it before `date` ended.
    @MainActor
    func withReviews(
        of path: String, for person: Person, in journal: Journal, before date: Date
    ) throws -> SongPracticed {
        let item = PracticeItem.song(path: path).key
        let runs = try journal.reviewRuns(for: person).filter {
            $0.item == item && $0.playedAt < date
        }
        var practiced = self
        practiced.reviewsStoppedInARow =
            ReviewTarget.LearnedSong(
                path: path, runs: Journal.songReviews(among: runs),
                learnedAt: try journal.canPlayDates(for: person)[path]
            ).stoppedInARow
        practiced.lastSlippedPartID = runs.last?.slippedIn?.id
        practiced.lastReviewedPartID = runs.last?.part?.id
        return practiced
    }
}

/// A step's first run as it was played, and when.
struct FirstRun {
    let played: HowPlayed
    let at: Date
}
