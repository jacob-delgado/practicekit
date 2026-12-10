import Journal
import Practice

/// An answer to what a review's run through asks.
enum RunThroughAnswer {
    /// The missed run kept going to the end, or stopped.
    case keptGoing(Bool)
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

    /// Whether `rep`'s key does anything now: marks a run, or answers the
    /// run through's question. Asked where it slipped, only Miss does: it
    /// skips saying.
    func canMark(_ rep: Rep) -> Bool {
        switch run.runThrough?.phase {
        case .askingIfItKeptGoing: run.isRunning
        case .askingWhereItSlipped: run.isRunning && rep == .miss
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
        switch run.runThrough?.phase {
        case .askingIfItKeptGoing: answer(.keptGoing(rep == .clean))
        case .askingWhereItSlipped where rep == .miss: answer(.slipped(in: nil))
        default: break
        }
    }

    /// The run slipped in `part`, or nil when the person skips saying.
    func runThroughSlipped(in part: SongFocus.Part?) {
        answer(.slipped(in: part))
    }

    /// Once a missed run is rated, keeps how it ended and where it slipped
    /// beside it; a clean run's mark says all.
    func keepRunThrough() {
        guard case .rated(let ending, let part) = run.runThrough?.phase, ending != .clean else {
            return
        }
        let step = record.orderedSteps[run.index]
        let slipped = part.map { ReviewRun.Part(id: $0.id, name: $0.name) }
        problems.attempt(.notSaved("how your run through ended")) { [journal] in
            try journal.recordRunThrough(
                ending == .stopped ? .stopped : .keptGoing, slippedIn: slipped, in: step)
        }
    }

    /// The tempo a play-through's song was left off at, to play its run
    /// at: the last it held clean in a row, or else the last it was played
    /// at. Nil for a review, played at full speed, for today's song, which
    /// plays as this session left it, and once the run is played.
    var runThroughLeftOffBPM: Int? {
        guard runThrough?.phase == .awaitingRun, let review, review.kind == .playThrough,
            review.path != songPath
        else { return nil }
        return reviewSongBefore.held.last?.bpm ?? reviewSongBefore.lastTempoBPM
    }

    /// The tempo the step's first run asks for, where its song was left
    /// off: a cold run's, or a play-through's.
    var leftOffBPM: Int? { coldRunLeftOffBPM ?? runThroughLeftOffBPM }

    /// The current step's name: "Review", or "Play-through" for a review
    /// of a song not learned yet.
    var stepTitle: String { practiceStep.title(review: review) }

    /// `step`'s name in the session's steps.
    func title(of step: PracticeStep) -> String { step.title(review: review) }

    /// The run through asked for, by the song's name, set up as it is
    /// played: a review with the band, its guitar off, at full speed; a
    /// play-through of another song where it was left off; today's song
    /// as the session left it.
    var runThroughPrompt: String {
        let song = reviewSongName
        let comeBack =
            " If you lose your place, come back in at the next chord: the band doesn't stop."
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

    /// What the rated run means: "You still know Harbor Road. Go on with
    /// Next Step (⌘→)."; nil before it is rated.
    var runThroughOutcome: String? {
        guard case .rated(let ending, _) = run.runThrough?.phase else { return nil }
        let isReview = review?.kind == .review
        return switch ending {
        case .clean where isReview: "You still know \(reviewSongName). Go on with Next Step (⌘→)."
        case .clean: "Go on with Next Step (⌘→)."
        case .keptGoing: "You kept going: that's the skill."
        case .stopped where isReview: "Normal for a song you haven't played in a while."
        case .stopped: "Normal for a song you're still learning."
        }
    }

    /// What comes after a missed run: the part it slipped in, looped to
    /// clean, then the song through once more. Nil before it is rated,
    /// and for a clean run.
    var runThroughNext: String? {
        guard case .rated(let ending, let part) = run.runThrough?.phase, ending != .clean else {
            return nil
        }
        let place = part.map { "the \($0.name)" } ?? "where it slipped"
        return "Only that first run counts. Loop \(place) a little slower, playing into it from "
            + "the bar before, to \(coach.target) clean in a row; then play \(reviewSongName) "
            + "through once more."
    }

    /// The part a missed run through slipped in, once said.
    var slippedPart: SongFocus.Part? {
        guard case .rated(_, let part) = run.runThrough?.phase else { return nil }
        return part
    }

    /// The tempo to loop the part it slipped in at: a little slower than
    /// the run, by the coach's usual step down.
    var slipLoopBPM: Int? { stepFirstRunBPM.map { max($0 - rules.tempoDown, 1) } }

    /// Whether a learned song's review stopped as often in a row as
    /// makes it slipping, with the reviews before it: then it is offered
    /// back to Working On.
    var reviewIsSlipping: Bool {
        guard let review, review.kind == .review,
            case .rated(.stopped, _) = run.runThrough?.phase
        else { return false }
        let song = ReviewTarget.LearnedSong(
            path: review.path, lastReviewed: now,
            stoppedInARow: reviewSongBefore.reviewsStoppedInARow + 1)
        return song.isSlipping(rules: rules)
    }

    /// Why a slipping song is offered back to Working On: "Harbor Road is
    /// slipping: it stopped in its last 2 reviews. Move it back to Working
    /// On?"; nil while it isn't.
    var slippingLine: String? {
        guard reviewIsSlipping else { return nil }
        let reviews = reviewSongBefore.reviewsStoppedInARow + 1
        return "\(reviewSongName) is slipping: it stopped in its last \(reviews) reviews. Move "
            + "it back to Working On?"
    }

    /// The review's song, as its step names it.
    private var reviewSongName: String { details[run.index] ?? "the song" }
}
