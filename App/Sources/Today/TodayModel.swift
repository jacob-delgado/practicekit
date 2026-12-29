import Coaching
import Foundation
import Journal
import Library
import Observation
import Practice
import PracticeVocabulary
import Theory

/// Today's plan before a session: the song, the length, the goals, and how
/// the week is going.
@MainActor
@Observable
final class TodayModel {
    /// How the day is planned: its length, and the sitting the plan is
    /// for (``DayPlan``).
    private(set) var day = DayPlan() {
        didSet { replan() }
    }
    /// How long the person plans to practice; nothing is preselected.
    /// Choosing one is the day plan's event (``DayPlan/choose(_:)``).
    var length: PlannedLength {
        get { day.length }
        set { carryOut(day.choose(newValue)) }
    }
    /// The minutes planned, if chosen.
    var minutes: Int? { length.minutes }
    /// Which sitting of the day the plan is for: past an hour and a half
    /// the day is two, unless the person plans it as one, and the second
    /// is planned once the first starts.
    var sitting: Sitting { day.sitting }
    /// What to work on: a song (or a part), drills, or both.
    private(set) var focus = PracticeFocus() {
        didSet {
            replan()
            if focus.song?.song != oldValue.song?.song { checkProgress() }
        }
    }
    /// The plan as it stands (``TodayPlan``): what's still missing, or the
    /// suggestion as the person edits it.
    private(set) var plan = TodayPlan.waiting(.chooseFirst)
    /// The sheet showing, if any (``TodaySheet``): opened by ``open(_:)``
    /// and closed by ``close(_:)``, one at a time.
    private(set) var sheet: TodaySheet?
    /// Whether the song was played in an earlier sitting today, so the
    /// plan doesn't open by hearing it again.
    private(set) var songToday = SessionPlan.SongToday.notYetPlayed {
        didSet { replan() }
    }
    /// When the guitar was last tuned with the tuner the app opens on, as
    /// the tuner records it for every window: a plan made within the hour
    /// after leaves Tune out.
    var launchTunedAt: Date? {
        didSet { replan() }
    }
    /// How long each review's run through takes, in the order the
    /// reviews play, once read: the plan gives each review that long
    /// where it can (TodayModel+PlanTargets.swift).
    var reviewLengths: [RunThroughLength?] = [] {
        didSet { if reviewLengths != oldValue { replan() } }
    }
    /// The path's scale for today's scale drill: on day 7 a passed scale
    /// due for review, else the next on the path; what the step will show.
    private(set) var pathScale: ScaleStep?
    /// What the modes build on that is still to do, said short for Choose
    /// Scale to advise when a mode is chosen; nil once all are done.
    private(set) var modesStillToDo: String?
    /// The scales the person has passed, by id: a song's scale off the
    /// path starts in a shape they know.
    private(set) var scalesPassed: Set<String> = []
    /// Whether that scale is a review.
    private(set) var isPathReview = false
    /// The songs of the person's latest sessions, most recent first:
    /// what the review can play through.
    private(set) var recentSongs: [SongID] = []
    /// Where each song a review may play through was left off
    /// (docs/design.md, *Coach per step*). Those songs' with Today, the
    /// chosen song's as it is chosen.
    private(set) var leftOffTempos: [SongID: Int] = [:]
    /// The chosen song's tempo held, whole and section by section, read
    /// from its own sessions as it is chosen: for a section that has
    /// risen while the song's line stays flat.
    private(set) var chosenSongLines: HeldTempoLines?
    /// The songs the person can play: what a review is of first.
    private(set) var learnedSongs: [ReviewTarget.LearnedSong] = []
    /// The parts of songs a person can choose to work on, by song, as
    /// last read (``readPartsToChoose(of:)``).
    private(set) var partsToChoose: [SongID: [SongSection]] = [:]
    /// The song to work on.
    var songID: SongID? { focus.song?.song }
    /// The song's own scale, offered beside the path when its key is
    /// confirmed: read with ``readSongScale(in:)``, or set by a preview.
    var songScale: SongScale?
    /// Whether the chosen song has got better over its last practice days
    /// (``SongMomentum``).
    private(set) var momentum = SongMomentum.unread
    /// Whether the chosen song has gone its last practice days without
    /// getting better, so Today suggests dropping back and rebuilding.
    var isSongStuck: Bool { momentum.isStuck }
    /// The clean tempo it is stuck at, when it was by its tempo (not
    /// faster in its last practice days) rather than by passes.
    var stuckTempo: StuckTempo? { momentum.stuckTempo }
    private(set) var lessonDays: Set<Date> = []
    /// A reviewer's suggestions waiting for the person's answer.
    private(set) var suggestions: [ReportSuggestion] = []
    /// Whose it is, for good: nil while nobody practices.
    let person: Person?
    var newGoal = ""
    /// The kind of goal being added, and its number for a tempo, streak or
    /// minutes goal.
    var newGoalKind = Goal.Kind.text
    /// The number the goal being added aims for; empty, not 0, until typed.
    var newGoalTarget: Int?
    /// What the tempo or streak goal being added is for.
    var newGoalFor: GoalChoice?
    private(set) var goals: [Goal] = []
    /// The parts of songs the goals and suggestions are on, and the song
    /// chosen's, as they read (``readGoalParts(in:)``).
    var goalParts: [SectionID: GoalPart] = [:]
    /// The practice the goals are measured by: today's, and since each
    /// first day of a goal running longer than today.
    var goalPractice = GoalPractice.none
    /// This week's days and what each was or will be.
    private(set) var week = PracticeWeek.empty
    /// The start of today, which the week strip rings.
    private(set) var today = Date.now
    /// The method with the person's Settings applied (a break or not).
    var rules: PracticeRules {
        var rules = PracticeRules()
        rules.takesBreaks = preferences.plansBreaks
        return rules
    }
    /// The preferences of whoever practices, whose break reminder plans.
    let preferences: PreferencesModel
    /// The journal, or nil when it couldn't be opened.
    let journal: Journal
    /// Where journal work that fails is said.
    let problems: PersonProblems
    /// Edit › Undo Unmark Lesson Day, from the Session menu, while Today
    /// shows.
    let lessonUndo = UndoOffers()
    private let calendar = Calendar.current
    /// The reload under way, if any (``refresh()``).
    @ObservationIgnored private var loader: Task<Void, Never>?

    init(
        for person: Person?, journal: Journal, problems: PersonProblems,
        preferences: PreferencesModel
    ) {
        self.person = person
        self.journal = journal
        self.problems = problems
        self.preferences = preferences
    }

    /// The plan to approve, once there is one.
    var draft: PlanDraft? { plan.draft }

    /// What Edit Plan can add: the method's steps and what's chosen.
    var offeredSteps: [PracticeStep] { SessionPlan.steps(for: focus) }

    /// Opens Edit Plan, once there's a plan to edit: the plan as it
    /// stands now, opening by tuning if the hour after tuning has passed.
    func editPlan() {
        replan()
        if draft != nil { open(.editPlan) }
    }

    /// Opens `wanted`, unless another sheet shows: refused then, as Today
    /// shows one at a time (``TodaySheet``).
    func open(_ wanted: TodaySheet) {
        guard sheet == nil else { return }
        sheet = wanted
    }

    /// Closes `shown`, when it is the sheet showing.
    func close(_ shown: TodaySheet) {
        if sheet == shown { sheet = nil }
    }

    /// Waits for the hour after tuning to pass, then suggests a plan the
    /// person hasn't edited again, so the plan showing opens by tuning.
    func replanWhenTuningIsDue() async {
        guard let launchTunedAt else { return }
        let lapses = SessionPlan.Tuning.lapses(afterTuningAt: launchTunedAt)
        do {
            // A second past it, when the rule has it due; at once if it
            // passed while Today was closed.
            try await Task.sleep(for: .seconds(max(0, lapses.timeIntervalSinceNow + 1)))
        } catch {
            // Cancelled: Today closed, or the guitar tuned again, which
            // starts a wait of its own.
            return
        }
        replan()
    }

    /// Keeps the person's edits to the plan still showing; edits to one a
    /// new choice has since replaced are dropped.
    func keep(_ edited: PlanDraft) {
        plan = plan.keeping(edited)
    }

    /// Goes back to the plan as suggested.
    func resetPlan() {
        plan = plan.reset()
    }

    /// The plan for what's chosen now (``TodayPlan/replanned(for:fit:isEditing:)``):
    /// the same choices keep it and the person's edits to it; the hour
    /// after tuning passing, or a review's song length read late, refits
    /// it only as suggested and once Edit Plan closes. A new plan closes
    /// Edit Plan, as its edits were to the plan this one replaces.
    func replan() {
        let fit = PlanFit(
            tuning: SessionPlan.Tuning(launchTunedAt: launchTunedAt, now: .now),
            reviewLengths: reviewLengths)
        let next = plan.replanned(for: planInputs, fit: fit, isEditing: sheet == .editPlan)
        guard next != plan else { return }
        plan = next
        close(.editPlan)
    }

    /// What a plan is suggested from now: nil until something to work on
    /// and a length are chosen.
    private var planInputs: PlanInputs? {
        guard focus.isChosen, let minutes else { return nil }
        return PlanInputs(
            focus: focus, minutes: minutes, sitting: sitting, songToday: songToday,
            launchTunedAt: launchTunedAt, rules: rules)
    }

    /// Works on `song`, or one part of it.
    func chooseSong(_ song: SongID, part: SongSection? = nil) {
        focus.choose(
            part.map {
                .part(song, SongFocus.Part(id: $0.id, name: $0.name, seconds: $0.range))
            } ?? .whole(song))
    }

    /// Reads the parts of `songs` a person can choose to work on, by
    /// song: their confirmed sections. Try Again reads them again.
    func readPartsToChoose(of songs: [Song]) {
        let readAgain: @MainActor () -> Void = { [weak self] in
            self?.readPartsToChoose(of: songs)
        }
        let read = problems.read(.notRead("your songs' sections"), readAgain: readAgain) {
            try journal.sections(ofSongs: Set(songs.map(\.id))).mapValues {
                $0.all.filter(\.isConfirmed)
            }
        }
        partsToChoose = read ?? [:]
    }

    /// Works on no song.
    func clearSong() {
        focus.clearSong()
    }

    /// Turns the drill of `slot` on (its usual choice) or off.
    func setDrill(_ slot: Drill.Slot, on: Bool) {
        guard on else {
            focus.remove(slot)
            return
        }
        let drill: Drill =
            switch slot {
            case .warmUp: .warmUp
            case .scale: .scale(.nextOnPath)
            case .changes: .changes(.fromSong)
            }
        choose(drill)
    }

    /// Chooses `drill`: which scale, or which chord changes. Changes from
    /// the song need a song chosen first; without one, two chords are asked
    /// for instead.
    func choose(_ drill: Drill) {
        do {
            try focus.choose(drill)
        } catch {
            switch error {
            case .needsSong: open(.chooseChords)
            }
        }
    }

    /// Follows the part chosen to work on as the journal keeps it now:
    /// renamed or moved, in this window or another, it is chosen as it
    /// stands; removed, the whole song is worked on instead. The plan
    /// follows.
    func readChosenPart() {
        guard case .part(let song, let part) = focus.song else { return }
        problems.attempt(.notRead("the part of the song you chose")) { [self] in
            chooseSong(song, part: try journal.sections(of: song).all.first { $0.id == part.id })
        }
    }

    /// The part chosen to work on, if one is.
    var chosenPart: SongFocus.Part? {
        guard case .part(_, let part) = focus.song else { return nil }
        return part
    }

    /// Drops a song that can no longer play (deleted, or its stems gone).
    func check(_ songs: [Song]) {
        guard let songID = focus.song?.song,
            !songs.contains(where: { $0.id == songID && $0.isPlayable })
        else { return }
        focus.clearSong()
    }

    /// What each planned step works on, in words, for the journal.
    func details(of plan: ApprovedPlan, songs: [Song], on day: Date = .now) -> [String?] {
        let targets = targets(songs: songs)
        let steps = plan.steps.map(\.step)
        return zip(steps, targets.reviewTargets(of: steps)).map { step, review in
            step.detail(pathScale: targets.pathScale, review: review, on: day, songs: songs)
        }
    }

    /// Accepts or declines a reviewer's suggestion.
    func answer(_ suggestion: ReportSuggestion, accept: Bool) {
        guard let person else { return }
        let suggestionID = suggestion.id
        problems.attempt(.notSaved("your answer to the suggestion", of: suggestionID)) { [self] in
            if accept {
                try journal.accept(suggestion, for: person)
            } else {
                try journal.decline(suggestion)
            }
            refresh()
        }
    }
}

/// Today's reload, a part a turn of the main actor.
extension TodayModel {
    /// Reloads the goals, week, scales, reviews and recent songs, in place
    /// of a reload under way: a part a turn of the main actor
    /// (``TodayRead``), shown once all of it is read, then where the
    /// chosen song stands.
    func refresh() {
        guard let person else { return }
        readChosenPart()
        loader?.cancel()
        loader = Task { [weak self] in await self?.load(for: person) }
    }

    /// Stops the reload under way, as the person's screens go, or the
    /// window: what shows stays.
    func stopReading() {
        loader?.cancel()
    }

    /// Reads `person`'s day as of now, a part a turn, and shows it.
    private func load(for person: Person) async {
        let now = Date.now
        let readAgain: @MainActor () -> Void = { [weak self] in self?.refresh() }
        let problem = LibraryProblems.Problem.notRead("today's goals and your week")
        await problems.attempt(problem, beginAgain: readAgain) { [self] in
            do {
                var read = try TodayRead(
                    of: person, in: journal, now: now, rules: rules, calendar: calendar)
                await Task.yield()
                try Task.checkCancellation()
                try read.readLearnedSongs(of: person, in: journal)
                await Task.yield()
                try Task.checkCancellation()
                try read.readRecentSongs(of: person, in: journal, now: now, calendar: calendar)
                try show(read, for: person, now: now)
            } catch is CancellationError {
                // A newer reload shows, or none, with the screens gone.
            }
        }
        guard !Task.isCancelled else { return }
        replan()
        await Task.yield()
        guard !Task.isCancelled else { return }
        checkProgress()
    }

    #if DEBUG
        /// Reads `person`'s day in one turn and shows it, then where the
        /// chosen song stands: a preview draws what it read at once.
        func readAtOnce() {
            guard let person else { return }
            readChosenPart()
            problems.attempt(.notRead("today's goals and your week")) { [self] in
                let now = Date.now
                var read = try TodayRead(
                    of: person, in: journal, now: now, rules: rules, calendar: calendar)
                try read.readLearnedSongs(of: person, in: journal)
                try read.readRecentSongs(of: person, in: journal, now: now, calendar: calendar)
                try show(read, for: person, now: now)
            }
            replan()
            checkProgress()
        }
    #endif

    /// Shows `read`, `person`'s day as of `now`, all of it at once, with
    /// the goals it met checked off and a second sitting waiting taken up.
    private func show(_ read: TodayRead, for person: Person, now: Date) throws {
        goals = read.goals
        suggestions = read.suggestions
        today = read.today
        week = read.week
        lessonDays = read.lessonDays
        scalesPassed = read.scalesPassed
        modesStillToDo = read.modesStillToDo
        pathScale = read.pathScale
        isPathReview = read.isPathReview
        learnedSongs = read.learnedSongs
        recentSongs = read.recentSongs
        leftOffTempos = read.leftOffTempos
        try checkGoals(of: person, journal: journal, now: now)
        restoreSitting(for: person)
    }
}

extension TodayModel {
    /// The chosen song's section held a tempo step or more ahead of the
    /// whole song, with the tempo to try the song at, never past the full
    /// speed it has in `songs`: section work the song's flat line would
    /// hide.
    func sectionAhead(songs: [Song]) -> SectionAhead? {
        guard let songID else { return nil }
        let fullSpeed = songs.first { $0.id == songID }?.tempo.fullSpeedBPM
        return chosenSongLines?.sectionAhead(
            ofSong: songID, by: rules.tempoUp, fullSpeedBPM: fullSpeed)
    }
}

/// The chosen song: whether it was played earlier today, and whether it
/// has gone its last practice days without getting better.
extension TodayModel {
    /// Works out whether the chosen song was played earlier today and
    /// whether it is stuck; not, when its practice can't be read.
    private func checkProgress() {
        guard let person, let songID else {
            momentum = .unread
            chosenSongLines = nil
            if songToday != .notYetPlayed { songToday = .notYetPlayed }
            return
        }
        var today = SessionPlan.SongToday.notYetPlayed
        problems.attempt(.notRead("whether you played this song earlier today")) { [self] in
            let played = try journal.hasPlayedColdRun(
                ofSong: songID, for: person, onDayOf: .now, calendar: calendar)
            if played { today = .playedEarlier }
        }
        // Unread, the song is planned as new today: heard first again.
        if songToday != today { songToday = today }
        let read = problems.attempt(.notRead("your recent practice with this song")) { [self] in
            guard self.songID == songID else { return }
            try checkProgress(of: songID, for: person, in: journal, now: .now)
        }
        if !read {
            momentum = .unread
            chosenSongLines = nil
        }
    }

    /// Works out whether `songID` is stuck (``SongMomentum``) from its
    /// recent days
    /// (``PracticeVocabulary/PracticeMethod/recentWindow(endingOn:)``), as
    /// their summaries keep them, which give its tempo lines too. A day
    /// after today's, a sitting begun west of the date line, is one of
    /// them.
    private func checkProgress(
        of songID: SongID, for person: Person, in journal: Journal, now: Date
    ) throws {
        guard let recent = PracticeMethod.recentWindow(endingOn: DayNumber(now, in: calendar))
        else {
            momentum = .unread
            return
        }
        // One read of the song's recent days for its lines and its
        // momentum alike.
        let practice = try journal.recentPractice(
            ofSong: songID, for: person, from: recent.lowerBound, calendar: calendar)
        readChosenSong(songID, from: practice, now: now)
        momentum = SongMomentum(recent: practice, rules: rules)
    }

    /// Keeps the tempo lines of `songID`, the chosen song, from
    /// `practice`, its recent days, and where it was left off as of
    /// `now`, for a play-through of it.
    private func readChosenSong(_ songID: SongID, from practice: RecentSongPractice, now: Date) {
        chosenSongLines = practice.lines
        // After a break its recent days hold nothing: Today's read of
        // before the break stays.
        let leftOff = PracticeProgress.leftOff(
            held: (practice.lines.songs[songID] ?? []).map { ($0.day, $0.bpm) },
            lastPlayed: practice.lastPlayed.map { ($0.day, $0.bpm) }, today: now,
            calendar: calendar)
        if let leftOff { leftOffTempos[songID] = leftOff.bpm }
    }
}

/// A long day's two sittings: the note on the plan, and the second kept
/// for the person's return.
extension TodayModel {
    /// What the plan says about the day's sittings: past an hour and a
    /// half, that it is the first of two, how one sitting takes it, or,
    /// for the second, how long the day has gone; edited past an hour and
    /// a half, the break the method advises.
    var sittingNote: String? {
        guard let minutes else { return nil }
        let sittings = SessionPlan.sittings(of: minutes)
        let gap = SessionPlan.sittingGapMinutes
        switch sitting {
        case .first where sittings.count == 2:
            return
                "Over \(SessionPlan.longest) minutes is better as two sittings. This plan is the first \(sittings[0]) minutes; then take at least \(gap) minutes off the guitar, and come back to Today for the other \(sittings[1])."
        // Chosen as one sitting, never argued with; the break said only
        // when the plan takes it, as breaks may be off, or edited out.
        case .whole where sittings.count == 2:
            guard draft.map({ SessionPlan.hasLongBreak($0.steps) }) == true else { return nil }
            return
                "In one sitting, the plan takes a \(SessionPlan.longBreakMinutes)-minute break near the hour: by then focus and hands tire and mistakes creep in, and a real break lets the first hour sink in."
        case .first, .whole:
            guard let draft, draft.totalMinutes > SessionPlan.longest else { return nil }
            return
                "Over \(SessionPlan.longest) minutes is better as two sittings, with at least \(gap) minutes off the guitar between them."
        // The heading says which sitting, of how many minutes.
        case .second:
            return switch goalPractice.day.minutes {
            case 0: nil
            case 1: "You've practiced 1 minute today."
            case let minutes: "You've practiced \(minutes) minutes today."
            }
        }
    }

    /// How the day past an hour and a half is planned
    /// (``DayPlan/daySittings``). Setting it plans the day that way.
    var daySittings: DaySittings? {
        get { day.daySittings }
        set { if let newValue { day.plan(as: newValue) } }
    }

    /// The plan's heading for `total` minutes: a sitting of two says which,
    /// and of how many, since "Your 1-hour plan" after choosing two hours
    /// reads as the choice lost.
    func planTitle(minutes total: Int) -> String {
        switch sitting {
        case .first where daySittings == .two:
            "First sitting: \(total) of your \(minutes ?? total) minutes"
        case .second(let day):
            "Second sitting: \(total) of your \(day) minutes"
        case .first, .whole:
            "Your \(SessionPlan.lengthName(minutes: total)) plan"
        }
    }

    /// A session started from the plan. After the first of two sittings,
    /// Today keeps the second for the person's return, through a quit;
    /// after the second, the day's plan is done and a length is chosen
    /// afresh.
    func sittingStarted() {
        guard person != nil else { return }
        carryOut(day.sessionStarted())
    }

    /// The session just ended was a false start: after a long day's first
    /// sitting, no second waits, and the day is planned afresh.
    func sessionWasFalseStart() {
        carryOut(day.falseStart())
    }

    /// Takes up the second sitting `person` has waiting today, if any.
    private func restoreSitting(for person: Person) {
        day.restore(secondOfDay: person.secondSitting(waitingOn: DayNumber(today, in: calendar)))
    }

    /// Keeps the person's second sitting for their return, or forgets it,
    /// as the day plan's event said.
    private func carryOut(_ kept: DayPlan.Kept?) {
        guard let kept, let person else { return }
        switch kept {
        case .keep(let dayMinutes):
            // The day it starts on, even with Today open since before
            // midnight, and the same day when Try Again keeps it later.
            let startedOn = DayNumber(.now, in: calendar)
            problems.attempt(.notSaved("your second sitting")) { [journal] in
                try journal.keepSecondSitting(ofADayOf: dayMinutes, for: person, on: startedOn)
            }
        case .forget:
            problems.attempt(.notSaved("your second sitting")) { [self] in
                try journal.forgetSecondSitting(of: person)
            }
        }
    }
}

/// Today's lesson day, for Session › Mark Today as a Lesson Day.
extension TodayModel {
    /// Whether today is one of the person's lesson days.
    var isLessonToday: Bool { lessonDays.contains(today) }

    /// Marks today as a lesson day, or unmarks it, as the journal has it
    /// now, even with Today open since before midnight; the week shows it.
    func toggleLessonToday() {
        toggleLesson(on: calendar.startOfDay(for: .now))
    }

    /// Marks `day` as a lesson day, or unmarks it, taking the lesson's
    /// rating and note with it, which Edit › Undo Unmark Lesson Day puts
    /// back.
    private func toggleLesson(on day: Date) {
        guard let person else { return }
        problems.attempt(.notSaved("the lesson day", of: day)) { [self] in
            let unmarked = try journal.lesson(on: day, for: person, calendar: calendar)
            try journal.setLessonDay(unmarked == nil, on: day, for: person, calendar: calendar)
            if let unmarked {
                let (feeling, note) = (unmarked.feeling, unmarked.note)
                lessonUndo.offer(JournalModel.unmarkName) { [weak self] in
                    self?.putBackLesson(on: day, feeling: feeling, note: note)
                }
            }
            refresh()
        }
    }

    /// Puts back the lesson on `day` as it was unmarked, as Edit › Undo
    /// Unmark Lesson Day; Redo unmarks it again.
    private func putBackLesson(on day: Date, feeling: PracticeSession.Feeling?, note: String) {
        guard let person else { return }
        problems.attempt(.notSaved("the lesson day", of: day)) { [self] in
            try journal.rateLesson(
                on: day, for: person, feeling: feeling, note: note, calendar: calendar)
            lessonUndo.offer(JournalModel.unmarkName) { [weak self] in
                self?.toggleLesson(on: day)
            }
            refresh()
        }
    }
}

/// The song's own scale, offered beside the path.
extension TodayModel {
    /// Reads the scale of the song to work on, among `songs`, again, at the
    /// Key the person plays it at.
    func readSongScale(in songs: [Song]) {
        let song = songID.flatMap { songID in songs.first { $0.id == songID } }
        let readAgain: @MainActor () -> Void = { [weak self] in self?.readSongScale(in: songs) }
        guard let song, let shift = keyShift(of: song, readAgain: readAgain) else {
            songScale = nil
            return
        }
        songScale = SongScale(of: song, at: shift, passed: scalesPassed)
    }

    /// The Key the person plays `song` at, as they keep it in the player;
    /// as recorded while nobody practices. Nil when it couldn't be read,
    /// which is said, Try Again calling `readAgain`.
    private func keyShift(
        of song: Song, readAgain: @escaping @MainActor () -> Void
    ) -> KeyShift? {
        guard let person else { return KeyShift.none }
        let journal = journal
        return problems.read(.notRead("\(song.name)'s key setting"), readAgain: readAgain) {
            try journal.songSettings(of: song.id, for: person).keyShift
        }
    }
}

/// What the song's scale is read from: the song to work on, and the scales
/// passed, which choose the shape it starts in.
struct SongScaleSource: Equatable {
    let song: SongID?
    let passed: Set<String>
}
