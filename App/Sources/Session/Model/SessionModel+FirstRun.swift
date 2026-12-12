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
    var firstRunSaid: String? {
        guard let step = run.namedFirstRunStep, let first = run.coaches[step].firstRun else {
            return nil
        }
        return said(first, inStep: step)
    }

    /// What the cold run asks for: "Cold run first: play Harbor Road once,
    /// before practicing it.", or "the Chorus of Harbor Road" on a step on
    /// the chorus, whose cold run is the chorus's. It names the song, not
    /// warming up, since it comes right after the warm-up, which warms the
    /// hands and not the song; the tempo it was left off at, which is what
    /// a cold run tests; and that a miss is normal before one can feel like
    /// failing, except where the run can count toward playing it alone,
    /// which says what a miss does after one.
    var coldRunPrompt: String {
        let song = songName ?? "the song"
        let played = stepSong?.part.map { "the \($0.name) of \(song)" } ?? song
        let prompt = "Cold run first: play \(played) once, before practicing it."
        guard coldRunCanCount == nil else { return prompt }
        let tempo = coldRunLeftOffBPM.map { " Play it at \($0) BPM, where you left off." } ?? ""
        return prompt + tempo + " A miss is normal: it shows what to work on today."
    }

    /// Where the song was left off, for its cold run: the tempo last held
    /// of the whole song, under its full speed; nil once it has held full
    /// speed on any day, as the cold run then asks for full speed, even
    /// after a slower day; on a part, to the click, or never held.
    var coldRunLeftOffBPM: Int? {
        guard coach.awaitsColdRun, !stepPlaysWithClick, case .whole = stepSong,
            fullSpeedStage == .belowFullSpeed,
            let leftOff = songBefore.held.last?.bpm, let fullSpeed = sessionSongFullSpeedBPM,
            leftOff < fullSpeed
        else { return nil }
        return leftOff
    }

    /// How the step's first run went, as played, once played: "Cold run:
    /// clean at 72 of 92 BPM", or a later sitting's "First run: …"; for a
    /// cold run slower than where the song was left off, where to go from
    /// there. Clean, it didn't test the tempo left off at, so the reps
    /// start at its tempo and go on to that; missed, they work back up.
    var stepFirstRunLine: String? {
        if let runThroughLine { return runThroughLine }
        guard let first = coach.firstRun else { return nil }
        let label =
            coach.coldRun != nil
            ? "Cold run" : practiceStep == .review ? "Once through" : "First run"
        let line = "\(label): \(said(first, inStep: run.index))"
        guard let slower = slowerThanLeftOff(inStep: run.index) else { return line }
        return switch first {
        case .clean:
            "\(line). It didn't test that tempo: start your reps at \(slower.bpm), then "
                + "\(slower.leftOff)."
        case .miss: "\(line). Work back up from \(slower.bpm)."
        }
    }

    /// The tempo the step's first run played at, when the song's tempo is
    /// known.
    var stepFirstRunBPM: Int? { howFirstRunPlayed(inStep: run.index).tempoBPM }

    /// How the step's first run was played.
    var stepFirstRunPlayed: HowPlayed { howFirstRunPlayed(inStep: run.index) }

    /// How the first run of step `step` went, and, for a cold run of the
    /// whole song slower than where the song was left off, that tempo:
    /// "clean at 64 of 92 BPM; you left off at 70 BPM". A clean cold run
    /// well under the last day's would otherwise read as a success.
    private func said(_ first: Rep, inStep step: Int) -> String {
        let words = howFirstRunPlayed(inStep: step).said(first)
        guard let slower = slowerThanLeftOff(inStep: step) else { return words }
        return "\(words); you left off at \(slower.leftOff) BPM"
    }

    /// The tempo of step `step`'s cold run of the whole song and where the
    /// song was left off, when it was slower than that; nil otherwise, and
    /// for a run at full speed, held past it before, which is what it asks
    /// for.
    private func slowerThanLeftOff(inStep step: Int) -> (bpm: Int, leftOff: Int)? {
        let played = howFirstRunPlayed(inStep: step)
        guard run.coaches[step].coldRun != nil, case .whole = song(ofStep: step),
            played.covering == .wholeSong, let bpm = played.tempoBPM,
            let leftOff = songBefore.held.last?.bpm, bpm < leftOff,
            bpm < played.fullSpeedBPM ?? .max
        else { return nil }
        return (bpm, leftOff)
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
    var playsAPlainLoop: Bool {
        guard run.step.kind.chartsRuns, case .loop = songPlaying.covering else { return false }
        return true
    }

    /// What the count of clean in a row is for, while a step on the song
    /// plays a stretch other than its own: "Chorus alone", "the whole
    /// song" in a step on one part, or a loop's, said to be left off
    /// Progress only in a step whose runs it charts; nil for the step's
    /// own.
    var countsFor: String? {
        guard run.step.kind.playsSong else { return nil }
        switch songPlaying.covering {
        case .wholeSong:
            if case .part = stepSong { return "the whole song" }
            return nil
        case .section(let id, let name, _):
            if case .part(_, let part) = stepSong, part.id == id { return nil }
            return "\(name) alone"
        case .loop:
            return run.step.kind.chartsRuns ? "a loop, which Progress doesn't show" : "a loop"
        }
    }
}

/// Where a session learns what a run on its song covered: the player
/// showing that song.
@MainActor
protocol RunsPlayed: AnyObject {
    /// What was played since the last run was marked, forgotten as it is
    /// read; nil when nothing was.
    func takePlayed() -> PlayedSinceLastRun?
    /// Forgets what was played since the last run: what comes next starts
    /// the run afresh. A set-up forgets through
    /// ``SessionModel/forgetPlayed(on:)``, which forgets what players
    /// closed on the step played too.
    func forgetPlayed()
    /// The song it shows, by its path in the library.
    var songPath: String { get }
    /// The song's parts the person confirmed: where a review's run
    /// through can have slipped.
    var songParts: [SongFocus.Part] { get }
    /// Loops `part` from a bar before it to a bar after, or with none
    /// clears the loop.
    func loop(_ part: SongFocus.Part?)
    /// Sets the song up for a run that tests it: full speed, in the band's
    /// key, its guitar off, and `part`, when given, looped.
    func setUpForTheTest(looping part: SongFocus.Part?)
    /// The run was marked: a take recorded of it stops and is kept.
    func runMarked()
    /// The run's take can no longer be the run's, as another step begins
    /// or the song is set up otherwise: a take recorded of it stops and is
    /// kept, and one arming or armed is not made.
    func endTheRun()
}

/// Whether the day's cold run can count toward playing the song alone.
extension SessionModel {
    /// What a first run after the day's cold run asks for: a step on a
    /// part plays the part, and on the part missed most from the bar
    /// before it, where the loop it sets starts.
    var firstRunPrompt: String {
        let counts = "It counts toward \(coach.target) clean in a row."
        guard let part = run.step.step.song?.part else {
            return "First run: play it once, straight through. \(counts)"
        }
        guard case .partMissedMost = run.step.step else {
            return "First run: play the \(part.name) once. \(counts)"
        }
        return "First run: play the \(part.name) once, from the bar before. \(counts)"
    }

    /// How far the song was past full speed as the session started, by
    /// its full speed as last shown; nil until it shows one.
    var fullSpeedStage: FullSpeedStage? {
        guard let fullSpeed = sessionSongFullSpeedBPM else { return nil }
        return FullSpeedStage(
            held: songBefore.held, coldRuns: songBefore.coldRuns, fullSpeedBPM: fullSpeed,
            coldRunDaysNeeded: rules.coldRunDaysToPass)
    }

    /// Before the day's cold run of the whole song, once the song holds
    /// full speed, why this run can count toward playing it alone: "You've
    /// played Harbor Road 5 clean in a row at full speed, so the cold run
    /// is the test: clean at full speed, in the song's own key, with its
    /// guitar off, on 2 different days means you can play it." Which day
    /// today can be is said with how the step set the song up, as with
    /// the guitar brought back it can't be one. What a miss does is said
    /// after one, not before. Nil otherwise.
    var coldRunCanCount: String? {
        guard coldRunDay != nil else { return nil }
        return "You've played \(songName ?? "the song") \(rules.cleanToPass) clean in a row "
            + "at full speed, so the cold run is the test: clean at full speed, in the song's "
            + "own key, with its guitar off, on \(rules.coldRunDaysToPass) different days "
            + "means you can play it."
    }

    /// Before the day's cold run of the whole song, once the song holds
    /// full speed, which of the days that pass it today can be: 1 of 2.
    var coldRunDay: Int? {
        guard coach.awaitsColdRun, !stepPlaysWithClick, case .whole = stepSong,
            case .atFullSpeed(_, let days) = fullSpeedStage
        else { return nil }
        return days + 1
    }

    /// Whether the run can be recorded for the teacher: a cold run that
    /// can count, on `player` playing the step's song, set up as it counts
    /// (full speed, the song's guitar off, in its own key). A beginner
    /// grades their own Clean generously, and the claim that the song is
    /// learned rests on it.
    func canRecordTheRun(on player: PlayerModel) -> Bool {
        !awaitsScaleFromMemory && coach.awaitsFirstRun && coldRunCanCount != nil
            && player.song.relativePath == stepSong?.path && player.isSetUpForTheTest
    }

    /// Sets the song up for the day's cold run that can count, once the
    /// step on it is on and the player shows the song: full speed, in the
    /// band's key, its guitar off. Once a step, so the guitar kept on stays
    /// on, coming back to the step.
    func setUpTheColdRunIfDue() {
        guard coldRunCanCount != nil, let player = stepPlayer, player.songPath == stepSong?.path,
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

/// What the day's cold run did toward playing the song alone.
enum ColdRunMilestone: Equatable {
    /// A day of the cold run played alone at full speed: `day` of
    /// `needed`.
    case day(Int, of: Int)
    /// The last of those days: the person can play the song.
    case songLearned
}

extension SessionModel {
    /// What this session's cold run did toward playing the song alone,
    /// once it held full speed: clean at full speed or past it, with the
    /// song's guitar off, in the band's key, a day of those the method
    /// asks for, or the last;
    /// nil for a cold run that didn't count, or none.
    var coldRunMilestone: ColdRunMilestone? {
        guard let step = run.coaches.firstIndex(where: { $0.coldRun != nil }),
            run.coaches[step].coldRun == .clean, case .whole = song(ofStep: step),
            case .atFullSpeed(_, let days) = fullSpeedStage
        else { return nil }
        guard howFirstRunPlayed(inStep: step).triesAlone else { return nil }
        let needed = rules.coldRunDaysToPass
        return days + 1 >= needed ? .songLearned : .day(days + 1, of: needed)
    }
}

/// A song's practice before a session: each day's tempo held for clean
/// runs in a row, and each day's cold run.
struct SongPracticed {
    var held: [DayTempo] = []
    var coldRuns: [ColdRunPoint] = []
    /// The tempo it was last played at, in its own step.
    var lastTempoBPM: Int?
    /// How many of its latest reviews stopped before the end, in a row;
    /// read only for a review's song.
    var reviewsStoppedInARow = 0
    /// The part its last review's run slipped in, by its identity; read
    /// only for a review's song.
    var lastSlippedPartID: String?
    /// The one part its last review played, by its identity; nil when it
    /// played the whole song. Read only for a review's song.
    var lastReviewedPartID: String?

    /// The tempo it was left off at: the last it held clean in a row, or
    /// else the last it was played at.
    var leftOffBPM: Int? { held.last?.bpm ?? lastTempoBPM }
}

extension SongPracticed {
    /// What `person` practiced of the song at `path` before `date`, held
    /// for `inARow` clean runs.
    @MainActor
    init(
        of path: String, for person: Person, in journal: Journal, before date: Date, inARow: Int
    ) throws {
        let ever = DateInterval(start: .distantPast, end: date)
        held = try journal.heldTempoLines(for: person, in: ever, inARow: inARow).songs[path] ?? []
        coldRuns = try journal.coldRuns(for: person, in: ever)[path] ?? []
        // Oldest first, so the last with a tempo is the latest.
        lastTempoBPM = try journal.sessions(for: person, in: ever)
            .filter { $0.songPath == path }.compactMap(\.songTempoBPM).last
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

/// How a run was played, or the session's song plays: its tempo at the
/// player's speed and the song's own (full speed), when known, whether the
/// song's guitar part was heard, what of the song it covers, and whether
/// it was to the song or the click alone.
struct HowPlayed: Equatable {
    /// What a run is played along to.
    enum Backing: Equatable {
        /// The song's tracks.
        case song
        /// The click alone, the song's tracks gone: not the song's run.
        case clickAlone
    }

    var tempoBPM: Int?
    var fullSpeedBPM: Int?
    var guitar = GuitarPart.heard
    /// How far Key moves the song from its recorded key.
    var keyShift = KeyShift.none
    var covering = PlayedStretch.wholeSong
    var backing = Backing.song
    /// How long the whole song plays at the player's speed, once loaded.
    var wholeRunSeconds: Double?
    /// How long the whole song plays at full speed, once loaded.
    var songSeconds: Double?

    /// "clean at 72 of 92 BPM", "not clean, at full speed (92 BPM), with
    /// the song's guitar off": the song's, not the one in the person's
    /// hands, which they'd otherwise turn down; "clean at 80 BPM, to the
    /// click alone". Played with Key moved, how far: "clean at 72 of 92
    /// BPM, with Key a half step up", which isn't the song in the band's key.
    func said(_ rep: Rep) -> String {
        let tempo = rep.said(atBPM: tempoBPM, fullSpeedBPM: fullSpeedBPM)
        switch backing {
        case .clickAlone: return tempo + ", to the click alone"
        case .song:
            return tempo + (keyShift.said.map { ", with Key \($0)" } ?? "")
                + (guitar == .silent ? ", with the song's guitar off" : "")
        }
    }

    /// Whether it was played as a day toward playing the song alone: the
    /// whole song, to its tracks, not a loop, at its full speed then or
    /// past it, with its guitar off, in the band's key.
    var triesAlone: Bool {
        guard backing == .song, covering == .wholeSong, guitar == .silent, keyShift == .none,
            let tempoBPM, let fullSpeedBPM
        else { return false }
        return tempoBPM >= fullSpeedBPM
    }

    /// What a run played so covered, as the journal keeps it: the click
    /// alone is none of the song's stretches.
    var coverage: RepCoverage {
        switch backing {
        case .song: covering.coverage
        case .clickAlone: .clickAlone
        }
    }
}

extension PlayedStretch {
    /// What a run over it covered, as the journal keeps it.
    var coverage: RepCoverage {
        switch self {
        case .wholeSong: .wholeSong
        case .section(let id, let name, _): .section(id: id, name: name)
        case .loop: .loop
        }
    }

    /// The loop a run over it was played over, as the journal keeps it;
    /// nil over the whole song. A section's runs go on by its identity,
    /// not its edges, so its loop needs no leeway.
    var loop: RepLoop? {
        switch self {
        case .wholeSong: nil
        case .section(_, _, let loop): RepLoop(seconds: loop, leeway: 0)
        case .loop(let passage): RepLoop(seconds: passage.seconds, leeway: passage.leeway)
        }
    }
}
