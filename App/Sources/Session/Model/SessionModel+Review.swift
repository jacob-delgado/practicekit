import Foundation
import Journal
import Practice

/// An answer to what a review's run through asks.
enum RunThroughAnswer {
    /// The missed run kept going to the end, or stopped.
    case ended(RunThrough.Miss)
    /// It slipped in this part; nil when the person skips saying.
    case slipped(in: SongFocus.Part?)
}

/// A review's run through its song (Practice's ``RunThrough``): while it
/// asks how a missed run ended or where it slipped, Clean and Miss answer
/// it, as a pedal sends no other keys; rated, how it ended is kept beside
/// the run, and the coach says what comes next.
extension SessionModel {
    /// The review step's run through; nil on any other step.
    var runThrough: RunThrough? { run.runThrough }

    /// What the current step reviews; nil on any other step.
    var review: ReviewTarget? { reviews.indices.contains(index) ? reviews[index] : nil }

    /// The current review's song's practice before this session.
    var reviewSongBefore: SongPracticed {
        review.flatMap { reviewSongsBefore[$0.path] } ?? SongPracticed()
    }

    /// How long a question shows before it takes an answer: a second
    /// press meant for the run, a moment late, isn't an answer to a
    /// question not yet read.
    static let answerDelay: TimeInterval = 0.4

    /// Notes when a question about the run through appears, or that none
    /// is showing, after a mark or an answer.
    func noteQuestion() {
        questionAskedAt = run.runThrough?.isAsking == true ? .now : nil
    }

    /// Whether the question showing takes an answer yet
    /// (``answerDelay``).
    var takesAnswers: Bool {
        // Read so a view asking looks again once answers open.
        _ = answersOpened
        return questionAskedAt.map { Date.now.timeIntervalSince($0) >= Self.answerDelay } ?? true
    }

    /// Waits out the moment a question takes no answer, then has the
    /// views showing it look again; cancelled, as the question moved on,
    /// the next one waits its own.
    func openAnswers() async {
        do {
            try await Task.sleep(for: .seconds(Self.answerDelay))
        } catch {
            return
        }
        answersOpened += 1
    }

    /// Whether `rep`'s key does anything now: marks a run, or answers the
    /// run through's question, once it takes answers. Asked where it
    /// slipped, only Miss does: it skips saying.
    func canMark(_ rep: Rep) -> Bool {
        switch run.runThrough?.phase {
        case .askingIfItKeptGoing: run.isRunning && takesAnswers
        case .askingWhereItSlipped: run.isRunning && takesAnswers && rep == .miss
        default: canRecordRep
        }
    }

    /// What Clean and Miss answer now, in the Session menu and on the
    /// buttons: a review's question names its answers.
    func markTitle(_ rep: Rep) -> String {
        switch run.runThrough?.phase {
        case .askingIfItKeptGoing: rep == .clean ? "Kept Going" : "Stopped"
        case .askingWhereItSlipped: rep == .clean ? "Clean" : "Skip"
        default: rep == .clean ? "Clean" : "Miss"
        }
    }

    /// Answers the run through's question with a mark: Clean kept going
    /// and Miss stopped; asked where it slipped, Miss skips saying.
    func answerRunThrough(with rep: Rep) {
        guard takesAnswers else { return }
        switch run.runThrough?.phase {
        case .askingIfItKeptGoing: answer(.ended(rep == .clean ? .keptGoing : .stopped))
        case .askingWhereItSlipped where rep == .miss: answer(.slipped(in: nil))
        default: break
        }
    }

    /// The run slipped in `part`, or nil when the person skips saying.
    func runThroughSlipped(in part: SongFocus.Part?) {
        answer(.slipped(in: part))
    }

    /// Keeps a review's run that is more than a rep in the journal: its
    /// run through, and a run once more after the part it slipped in held.
    func keepReviewRun(_ kind: RepCoach.Recorded.Run) {
        switch kind {
        case .runThrough: keepRunThrough()
        case .onceMore: keepOnceMore()
        case .coldRun, .firstRun, .rep: break
        }
    }

    /// Keeps the step's last run as a run once more.
    private func keepOnceMore() {
        let step = record.orderedSteps[run.index]
        problems.attempt(.notSaved("your run once more")) { [journal] in
            try journal.keepOnceMore(in: step)
        }
    }

    /// Keeps the run through as far as it is rated: as soon as it is
    /// marked, so a miss the person moves on from unanswered is kept as a
    /// miss, and again as each question is answered. Unsaved, the latest
    /// rating alone is tried again, after the run itself, and kept with
    /// that run alone, never a later one saved before it.
    func keepRunThrough() {
        guard let rating = runThroughRating, let playedAt = firstRuns[run.index]?.at else { return }
        let step = record.orderedSteps[run.index]
        problems.attempt(.notSaved("how your run through went", of: step.id)) { [journal] in
            try journal.keepRunThrough(rating, ofRunAt: playedAt, in: step)
        }
    }

    /// The run through as the journal and a report say it, in the words
    /// of the buttons that rated it: "Once through at full speed (92 BPM),
    /// the song's guitar off: miss, stopped, slipped in the Bridge"; nil
    /// before it is played, and on any other step.
    var runThroughLine: String? {
        guard let rating = runThroughRating else { return nil }
        let line =
            StepTally.RunThrough(
                rating, tempoBPM: stepFirstRunBPM, isGuitarOff: stepFirstRunPlayed.guitar == .silent
            ).line
        return line.prefix(1).uppercased() + line.dropFirst()
    }

    /// What VoiceOver says as the run through moves on, for someone who
    /// can't see the question appear: the question and its keys, then
    /// how it went. Nil before the run.
    var runThroughAnnouncement: String? {
        switch run.runThrough?.phase {
        case .awaitingRun, nil: nil
        case .askingIfItKeptGoing:
            "Did you keep going to the end? Return: Kept Going. Delete: Stopped."
        case .askingWhereItSlipped:
            "Where did it slip? Choose the part, or press Delete to skip."
        case .rated:
            [runThroughLine, runThroughOutcome].compactMap { $0 }.joined(separator: ". ")
        }
    }

    /// The run through as the journal keeps it: a review or a
    /// play-through, of the song or one part, at the song's full speed,
    /// and how it went so far; nil before it is played.
    private var runThroughRating: ReviewRun.Rating? {
        guard let runThrough = run.runThrough, let played = runThrough.played else { return nil }
        let ending: ReviewRun.Ending
        var slipped: SongFocus.Part?
        switch runThrough.phase {
        case .awaitingRun: return nil
        case .askingIfItKeptGoing: ending = .missed
        case .askingWhereItSlipped(let miss, _): ending = Self.kept(miss.ending)
        case .rated(let rated, let part):
            ending = Self.kept(rated)
            slipped = part
        }
        return ReviewRun.Rating(
            kind: review?.kind == .playThrough ? .playThrough : .review,
            part: played.part.map(Self.kept), fullSpeedBPM: played.fullSpeedBPM,
            ending: ending, slippedIn: slipped.map(Self.kept))
    }

    /// `ending` as the journal keeps it.
    private static func kept(_ ending: RunThrough.Ending) -> ReviewRun.Ending {
        switch ending {
        case .clean: .clean
        case .keptGoing: .keptGoing
        case .stopped: .stopped
        }
    }

    /// `part` as the journal keeps it, by its identity and its name now.
    private static func kept(_ part: SongFocus.Part) -> ReviewRun.Part {
        ReviewRun.Part(id: part.id, name: part.name)
    }

    /// The tempo a play-through's song was left off at, to play its run
    /// at: the last it held clean in a row, or else the last it was played
    /// at, though never past its full speed. Nil for a review, played at
    /// full speed, for today's song, which plays as this session left it,
    /// and once the run is played.
    var runThroughLeftOffBPM: Int? {
        guard runThrough?.phase == .awaitingRun, let review, review.path != songPath else {
            return nil
        }
        return review.kind.runTempoBPM(
            leftOffBPM: reviewSongBefore.leftOffBPM, fullSpeedBPM: songPlaying.fullSpeedBPM)
    }

    /// The part of its song a review plays once through when its step is
    /// shorter than the whole song takes, and a minute to set it up
    /// (docs/design.md, *Plan templates by length*), and why that part
    /// (``ReviewPart``). Nil while it plays the whole song, or the song
    /// has no parts marked to play one of.
    var reviewPartChosen: ReviewPart? {
        reviewPart(among: runsPlayed?.songParts, playing: songPlaying)
    }

    /// The part the review plays of its song, `playing` with `parts`
    /// marked (``reviewPartChosen``).
    private func reviewPart(among parts: [SongFocus.Part]?, playing: HowPlayed) -> ReviewPart? {
        guard run.step.kind == .review, let review, let parts, let seconds = playing.songSeconds
        else { return nil }
        let speed = review.kind.runSpeed(
            leftOffBPM: reviewSongBefore.leftOffBPM, fullSpeedBPM: playing.fullSpeedBPM)
        guard run.step.minutes < RunThroughLength(seconds: seconds / speed).minutes else {
            return nil
        }
        return ReviewPart(
            among: parts, lastSlippedID: reviewSongBefore.lastSlippedPartID,
            lastPlayedID: reviewSongBefore.lastReviewedPartID)
    }

    /// The part of its song a review plays once through
    /// (``reviewPartChosen``).
    var reviewPart: SongFocus.Part? { reviewPartChosen?.part }

    /// What a run marked now plays as the review's run through: the part
    /// chosen, or the whole song with the parts its player has, at the
    /// song's full speed showing. With the step's player closed (marked
    /// on another screen), as it showed when it closed.
    var runThroughPlaying: RunThrough.Played {
        if runsPlayed == nil, let shown = shownOnThisStep { return shown.runThrough }
        return runThrough(over: runsPlayed?.songParts, playing: songPlaying)
    }

    /// What the review's run through plays, its song `playing` with
    /// `parts` marked.
    func runThrough(over parts: [SongFocus.Part]?, playing: HowPlayed) -> RunThrough.Played {
        RunThrough.Played(
            reviewPart(among: parts, playing: playing).map { .part($0.part) }
                ?? .song(parts: parts ?? []),
            atFullSpeed: playing.fullSpeedBPM)
    }

    /// The tempo the step's first run asks for, where its song was left
    /// off: a cold run's, or a play-through's.
    var leftOffBPM: Int? { coldRunLeftOffBPM ?? runThroughLeftOffBPM }

    /// The tempo to set the step's song to as a player shows it, its
    /// tempo known: where it was left off, once a step; nil after, so a
    /// tempo the person chooses stays on coming back to it.
    func leftOffTempoToSet() -> Int? {
        leftOffSetUp.playerShown(asking: leftOffBPM)
    }

    /// The current step's name: "Review", or "Play-through" for a review
    /// of a song not learned yet.
    var stepTitle: String { practiceStep.title(review: review) }

    /// The name of the step at `index` in the session's steps.
    func title(ofStepAt index: Int) -> String {
        steps[index].title(review: reviews[index])
    }

    /// The run through asked for, by the song's name, set up as it is
    /// played: a review with the band, its guitar off, at full speed; a
    /// play-through of another song where it was left off; today's song
    /// as the session left it.
    var runThroughPrompt: String {
        let song = reviewSongName
        let comeBack =
            " If you lose your place, come back in at the next chord: the band doesn't stop."
        guard review != nil else {
            return "Play a song you know once with the band, start to finish." + comeBack
        }
        if let chosen = reviewPartChosen { return onePartPrompt(chosen) + comeBack }
        if review?.kind == .review {
            let fullSpeed = songPlaying.fullSpeedBPM.map { " (\($0) BPM)" } ?? ""
            return "Play \(song) once with the band, its guitar off, at full speed\(fullSpeed): "
                + "start to finish." + comeBack
        }
        if let bpm = runThroughLeftOffBPM {
            return "Play \(song) once, start to finish, at \(bpm) BPM, where you left off."
                + comeBack
        }
        return "Play \(song) once, start to finish." + comeBack
    }

    /// The run through one part asked for: "This step has time for one
    /// part of Harbor Road: the Bridge, where it slipped last time. Play
    /// it once with the band, its guitar off, at full speed (92 BPM), from
    /// the bar before."
    private func onePartPrompt(_ chosen: ReviewPart) -> String {
        let part = chosen.part
        let which =
            switch chosen.reason {
            case .slippedLastTime: ", where it slipped last time"
            case .after(let played): ", after the \(played.name) you played last time"
            case .first: ""
            }
        let how: String
        if review?.kind == .review {
            let fullSpeed = songPlaying.fullSpeedBPM.map { " (\($0) BPM)" } ?? ""
            how = " with the band, its guitar off, at full speed\(fullSpeed)"
        } else if let bpm = runThroughLeftOffBPM {
            how = ", at \(bpm) BPM, where you left off"
        } else {
            how = ""
        }
        let lead = Self.startsTheSong(part) ? "" : ", from the bar before"
        return "This step has time for one part of \(reviewSongName): the \(part.name)\(which). "
            + "Play it once\(how)\(lead)."
    }

    /// Whether `part` starts the song, with no bar before it to come in
    /// on.
    private static func startsTheSong(_ part: SongFocus.Part) -> Bool {
        part.seconds.lowerBound < 1
    }

    /// What the rated run means: "You still know Harbor Road. Go on with
    /// Next Step (⌘→)."; nil before it is rated. A review played slower,
    /// or with help, isn't the test of it, so it doesn't say it's known.
    var runThroughOutcome: String? {
        guard case .rated(let ending, _) = run.runThrough?.phase else { return nil }
        let isReview = review?.kind == .review
        return switch ending {
        case .clean where isReview:
            testMissing.map {
                "Clean as you played it. Next review, play it \($0): that's how you know you "
                    + "still have it. Go on with Next Step (⌘→)."
            } ?? "You still know \(reviewedName). Go on with Next Step (⌘→)."
        case .clean: "Go on with Next Step (⌘→)."
        case .keptGoing: "You kept going: that's the skill."
        case .stopped where isReview: "Normal: songs fade between reviews. That's what they catch."
        case .stopped: "Normal for a song you're still learning."
        }
    }

    /// What comes after a missed run: the part it slipped in, looped to
    /// clean, then the song through once more. Nil before it is rated,
    /// and for a clean run.
    var runThroughNext: String? {
        guard case .rated(let ending, let part) = run.runThrough?.phase, ending != .clean,
            isRepairing, coach.onceMore == nil
        else { return nil }
        let then =
            "to \(coach.target) clean in a row; then play \(playedOnceMore) once more. Finish "
            + "it even past the step's time."
        guard let part else {
            let tempo = slipLoopBPM.map { ", at \($0) BPM," } ?? ""
            return "Only that first run counts. Set a loop around where it slipped: press [ a bar "
                + "before it and ] a bar after. Play it a little slower\(tempo) \(then)"
        }
        let into = Self.startsTheSong(part) ? "" : "playing into it from the bar before, "
        return "Only that first run counts. Loop the \(part.name) a little slower, \(into)\(then)"
    }

    /// The parts the run through asks it slipped in, in the song's order,
    /// while it asks; none otherwise.
    var partsAsked: [SongFocus.Part] {
        guard case .askingWhereItSlipped(_, let parts) = run.runThrough?.phase else { return [] }
        return parts
    }

    /// Whether a missed run's part is still being looped: until it holds
    /// and the run once more after it is clean.
    var isRepairing: Bool { !coach.awaitsOnceMore && !coach.isDone }

    /// Whether the step is asked to finish past its time: a missed run
    /// through, its slip looped and the song played once more, which the
    /// step's minutes, planned for one run, don't hold.
    var stepMayRunOver: Bool {
        guard case .rated(let ending, _) = run.runThrough?.phase, ending != .clean else {
            return false
        }
        return !coach.isDone
    }

    /// Once the part it slipped in holds: "3 clean in a row on the
    /// Bridge: it holds. Now play Harbor Road through once more, as you
    /// did the first time."; nil until then, and after.
    var onceMoreAsked: String? {
        guard coach.awaitsOnceMore else { return nil }
        let place = slippedPart.map { " on the \($0.name)" } ?? ""
        return "\(coach.target) clean in a row\(place): it holds. Now play \(playedOnceMore) "
            + "once more, as you did the first time."
    }

    /// What the run once more plays: "Harbor Road through", or "the
    /// Verse" for a run over one part.
    private var playedOnceMore: String {
        reviewPart.map { "the \($0.name)" } ?? "\(reviewSongName) through"
    }

    /// How the last run once more went: missed, back to the loop; clean,
    /// on to the next step. Nil before one.
    var onceMoreSaid: String? {
        switch coach.onceMore {
        case .clean where coach.isDone: return "Once more: clean. Go on with Next Step (⌘→)."
        case .miss where isRepairing:
            let place = slippedPart.map { "the \($0.name)" } ?? "where it slipped"
            return "Once more: miss. Loop \(place) again to \(coach.target) clean in a row, then "
                + "play \(playedOnceMore) once more."
        default: return nil
        }
    }

    /// What counts as clean in the runs after the run through: any run's
    /// standard in the loop, as a listener hears it once more.
    var repCleanMeans: String {
        guard runThrough != nil, !coach.awaitsOnceMore else { return practiceStep.cleanMeans }
        return PracticeStep.cleanMeansOfAnyRun
    }

    /// The part a missed run through slipped in, once said.
    var slippedPart: SongFocus.Part? {
        guard case .rated(_, let part) = run.runThrough?.phase else { return nil }
        return part
    }

    /// The tempo to loop the part it slipped in at: a little slower than
    /// the run, by the coach's step down for the song's full speed.
    var slipLoopBPM: Int? {
        let down = rules.tempoDown(forFullSpeed: songPlaying.fullSpeedBPM)
        return stepFirstRunBPM.map { max($0 - down, 1) }
    }

    /// Whether a learned song's review stopped over the whole song as
    /// often in a row as makes it fading, with the reviews before it:
    /// then it is offered back to Working On.
    var reviewIsFading: Bool {
        guard let review, review.kind == .review, run.runThrough?.stoppedOverTheWholeSong == true
        else { return false }
        let song = ReviewTarget.LearnedSong(
            path: review.path, lastReviewed: now,
            stoppedInARow: reviewSongBefore.reviewsStoppedInARow + 1)
        return song.isFading(rules: rules)
    }

    /// Why a fading song is offered back to Working On: "Harbor Road is
    /// fading: it stopped in its last 2 reviews. Move it back to Working
    /// On?"; nil while it isn't.
    var fadingLine: String? {
        guard reviewIsFading else { return nil }
        let reviews = reviewSongBefore.reviewsStoppedInARow + 1
        return "\(reviewSongName) is fading: it stopped in its last \(reviews) reviews. Move "
            + "it back to Working On?"
    }

    /// The review's song, as its step names it.
    private var reviewSongName: String { details[run.index] ?? "the song" }

    /// What the run left out of the test a review asks, played as the
    /// band plays it, over all the step had time for: "at full speed and
    /// with the song's guitar off". Nil when it was the test.
    private var testMissing: String? {
        let played = stepFirstRunPlayed
        let missing = [
            (played.backing == .song, "with the band"),
            (reviewPart != nil || played.covering == .wholeSong, "start to finish"),
            ((played.tempoBPM ?? 0) >= (played.fullSpeedBPM ?? .max), "at full speed"),
            (played.guitar == .silent, "with the song's guitar off"),
            (played.keyShift == .none, "in the band's key"),
        ].filter { !$0.0 }.map(\.1)
        return missing.isEmpty ? nil : missing.formatted(.list(type: .and))
    }

    /// What the review played: its song, or one part of it ("the Bridge
    /// of Harbor Road").
    private var reviewedName: String {
        reviewPart.map { "the \($0.name) of \(reviewSongName)" } ?? reviewSongName
    }
}
