import Foundation
import Journal
import Library
import Observation
import Practice
import Theory

/// Today's plan before a session: the song, the length, the goals, and how
/// the week is going.
@MainActor
@Observable
final class TodayModel {
    /// The plan, once there's enough to suggest one: what's still missing
    /// in a sentence, or the suggestion (as the person edits it).
    enum PlanState: Equatable {
        case waiting(String)
        case ready(PlanDraft)
    }

    /// How long the person plans to practice; nothing is preselected.
    var length = PlannedLength.unchosen {
        didSet {
            // Another length chosen is another plan for the day, not the
            // second sitting of the last one. None chosen, as after a
            // session, keeps it for the return.
            if case .second(let day) = sitting, let chosen = length.minutes, chosen != day {
                leaveSecondSitting()
            }
            // One sitting was chosen for that length; another is split again.
            if sitting == .whole, length.minutes != oldValue.minutes { sitting = .first }
            replan()
        }
    }

    /// The minutes planned, if chosen.
    var minutes: Int? { length.minutes }
    /// Which sitting of the day the plan is for: past an hour and a half
    /// the day is two, unless the person plans it as one, and the second
    /// is planned once the first starts.
    private(set) var sitting = Sitting.first {
        didSet { replan() }
    }
    /// What to work on: a song (or a part), drills, or both.
    private(set) var focus = PracticeFocus() {
        didSet {
            replan()
            if focus.song?.path != oldValue.song?.path { checkProgress() }
        }
    }
    /// The plan as it stands.
    private(set) var planState = PlanState.waiting(TodayModel.choosePrompt)
    /// Whether the Edit Plan sheet is open.
    var isEditingPlan = false
    /// Whether the two-chord chooser is open: asked for, or chord changes
    /// turned on with no song to take them from.
    var isChoosingChords = false
    /// Whether Choose Scale is open, from its button or the Session menu.
    var isChoosingScale = false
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
    /// What a plan is suggested from; the same again keeps the plan as is.
    /// It holds when the guitar was tuned, not whether that was within the
    /// hour: the hour passing alone doesn't replace a plan and its edits.
    private struct PlanInputs: Equatable {
        let focus: PracticeFocus
        let minutes: Int
        let sitting: Sitting
        let songToday: SessionPlan.SongToday
        let launchTunedAt: Date?
        let rules: PracticeRules
    }
    /// What the plan showing was suggested for.
    @ObservationIgnored private var plannedFor: PlanInputs?
    /// How long the reviews' runs through took when the plan showing was
    /// suggested: read after it, from the songs' files.
    @ObservationIgnored private var plannedReviewLengths: [RunThroughLength?] = []
    /// Whether the plan showing was suggested with the guitar tuned within
    /// the hour, or due a tune.
    @ObservationIgnored private var plannedTuning: SessionPlan.Tuning?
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
    /// The songs practiced, by path, most recent first: what the review
    /// can be of.
    private(set) var recentSongPaths: [String] = []
    /// Each song's tempo held, whole and section by section, for a
    /// section that has risen while the song's line stays flat.
    private(set) var heldLines: HeldTempoLines?
    /// Each song's tempo when last practiced in its own step, by path.
    private(set) var lastSongTempos: [String: Int] = [:]
    /// The songs the person can play: what a review is of first.
    private(set) var learnedSongs: [ReviewTarget.LearnedSong] = []
    /// The song to work on, by its folder relative to the library.
    var songPath: String? { focus.song?.path }
    /// The song's own scale, offered beside the path when its key is
    /// confirmed: read with ``readSongScale(in:)``, or set by a preview.
    var songScale: SongScale?
    /// Whether the chosen song has gone its last practice days without a
    /// pass, so Today suggests dropping back and rebuilding.
    private(set) var isSongStuck = false
    /// The clean tempo it is stuck at, when it was by its tempo (not
    /// faster in its last practice days) rather than by passes.
    private(set) var stuckTempo: StuckTempo?
    private(set) var lessonDays: Set<Date> = []
    /// A reviewer's suggestions waiting for the person's answer.
    private(set) var suggestions: [ReportSuggestion] = []
    /// Whom Today shows: work for someone else leaves it as it is.
    private var shown = PersonShown()
    var newGoal = ""
    /// The kind of goal being added, and its number for a tempo, streak or
    /// minutes goal.
    var newGoalKind = Goal.Kind.text
    /// The number the goal being added aims for; empty, not 0, until typed.
    var newGoalTarget: Int?
    /// What the tempo or streak goal being added is for.
    var newGoalFor: GoalChoice?
    /// The item each of today's goals is for, by goal identity.
    var goalItems: [UUID: PracticeItem] = [:]
    private(set) var goals: [Goal] = []
    /// The targets of today's goals that have one, by goal.
    var targets: [UUID: Int] = [:]
    /// Today's practice, as the goals measure it.
    var todayTotals = PracticeProgress.DayTotals(steps: [], minutes: 0)
    /// The days each of today's goals runs, by goal: a teacher's from the
    /// day it was taken in until its date.
    var goalDays: [UUID: GoalDays] = [:]
    /// The practice since each first day of a goal running longer than
    /// today, as its goal measures it, by that day.
    var practiceSince: [Date: PracticeProgress.DayTotals] = [:]
    /// This week's days and what each was or will be.
    private(set) var week = PracticeWeek.empty
    /// The start of today, which the week strip rings.
    private(set) var today = Date.now
    /// The method with the person's Settings applied (a break or not).
    var rules: PracticeRules { AppSettings.rules }
    /// The journal, or nil when it couldn't be opened.
    let journal: Journal?
    /// Where journal work that fails is said.
    let problems: LibraryProblems
    private let calendar = Calendar.current
    private let secondSittings: SecondSittings

    init(journal: Journal?, problems: LibraryProblems, defaults: UserDefaults = .standard) {
        self.journal = journal
        self.problems = problems
        secondSittings = SecondSittings(defaults: defaults)
    }

    private static let choosePrompt =
        "Choose what to work on and how long, and your plan appears here."

    /// The plan to approve, once there is one.
    var draft: PlanDraft? {
        if case .ready(let draft) = planState { draft } else { nil }
    }

    /// What Edit Plan can add: the method's steps and what's chosen.
    var offeredSteps: [PracticeStep] { SessionPlan.steps(for: focus) }

    /// Opens Edit Plan, once there's a plan to edit: the plan as it
    /// stands now, opening by tuning if the hour after tuning has passed.
    func editPlan() {
        replan()
        isEditingPlan = draft != nil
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
        guard draft?.suggested == edited.suggested else { return }
        planState = .ready(edited)
    }

    /// Goes back to the plan as suggested.
    func resetPlan() {
        guard var draft else { return }
        draft.reset()
        planState = .ready(draft)
    }

    /// Suggests the plan again for what's chosen now; the method's numbers
    /// (a break or not) included. Edits to the old plan go with it.
    func replan() {
        guard focus.isChosen, let minutes else {
            show(.waiting(Self.choosePrompt), for: nil)
            return
        }
        // The same choices again (a refresh, a goal ticked, the same song
        // chosen) keep the plan and the person's edits to it.
        let inputs = PlanInputs(
            focus: focus, minutes: minutes, sitting: sitting, songToday: songToday,
            launchTunedAt: launchTunedAt, rules: rules)
        let tuning = SessionPlan.Tuning(launchTunedAt: launchTunedAt, now: .now)
        // The hour after tuning passing, or a review's song length read
        // late (from a sleeping disk, say), doesn't replace a plan the
        // person edited, or is editing in Edit Plan, whose edits the plan
        // as suggested doesn't show yet; one as suggested is suggested
        // again, opening by tuning or fitting its reviews, once the sheet
        // closes.
        let canRefit = draft?.isEdited == false && !isEditingPlan
        let refits =
            canRefit && (tuning != plannedTuning || reviewLengths != plannedReviewLengths)
        guard inputs != plannedFor || draft == nil || refits else { return }
        do {
            let steps = try SessionPlan.suggest(
                minutes: sitting.plannedMinutes(ofDay: minutes), focus: focus, rules: rules,
                songToday: songToday, tuning: tuning, reviewLengths: reviewLengths)
            show(.ready(PlanDraft(suggested: steps)), for: inputs)
            plannedTuning = tuning
            plannedReviewLengths = reviewLengths
        } catch SessionPlan.Failure.tooShort(let minimum) {
            show(.waiting("A session is at least \(minimum) minutes."), for: nil)
        } catch {
            show(.waiting(Self.choosePrompt), for: nil)
        }
    }

    /// Shows a new plan, or why there isn't one. Edit Plan closes: its
    /// edits were to the plan this one replaces.
    private func show(_ state: PlanState, for inputs: PlanInputs?) {
        planState = state
        plannedFor = inputs
        isEditingPlan = false
    }

    /// Works on `path`, or one part of it.
    func chooseSong(_ path: String, part: SongSection? = nil) {
        focus.choose(
            part.map {
                .part(
                    path: path,
                    SongFocus.Part(id: $0.id.uuidString, name: $0.name, seconds: $0.range))
            } ?? .whole(path: path))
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
            case .needsSong: isChoosingChords = true
            }
        }
    }

    /// Drops a song that can no longer play (deleted, or its stems gone).
    func check(_ songs: [Song]) {
        guard let path = focus.song?.path,
            !songs.contains(where: { $0.relativePath == path && $0.isPlayable })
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

    /// Reloads the goals and week for `person`.
    func refresh(for person: Person?) {
        guard let journal, let person else { return }
        shown.person = person
        problems.attempt(.notRead("today's goals and your week")) { [self] in
            guard shown.shows(person) else { return }
            defer { replan() }
            try load(for: person, from: journal, now: .now)
            restoreSitting(for: person)
        }
        checkProgress()
    }

    /// Reads `person`'s goals, week and scale path as of `now`.
    private func load(for person: Person, from journal: Journal, now: Date) throws {
        goals = try journal.goals(for: person, on: now)
        try checkGoals(of: person, journal: journal, now: now)
        suggestions = try journal.pendingSuggestions(for: person)
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: now) else { return }
        today = calendar.startOfDay(for: now)
        week = PracticeWeek(
            days: (0..<7).compactMap {
                calendar.date(byAdding: .day, value: $0, to: interval.start)
            },
            practice: try journal.practiceDays(for: person, in: interval),
            firstPracticeDay: try journal.practiceDays(
                for: person, in: DateInterval(start: .distantPast, end: now)
            ).keys.min(),
            today: today)
        lessonDays = try journal.lessonDays(for: person, in: interval)
        scalesPassed = Set(
            try journal.scaleProgress(for: person).filter { $0.value.passedAt != nil }.keys)
        modesStillToDo = TheoryLesson.modesStillToDo(
            done: try journal.theoryLessonsDone(for: person), passedScales: scalesPassed)
        let day = ScalePath.forDay(try journal.scaleHistories(for: person), on: now, rules: rules)
        pathScale = day?.step
        if case .review = day { isPathReview = true } else { isPathReview = false }
        learnedSongs = try Self.learnedSongs(of: person, in: journal)
        let sessions = try journal.sessions(
            for: person, in: DateInterval(start: .distantPast, end: now))
        var seen = Set<String>()
        recentSongPaths = sessions.reversed().compactMap(\.songPath).filter {
            seen.insert($0).inserted
        }
        lastSongTempos = Self.lastTempos(in: sessions)
        // Read by person, not over every rep of `sessions`: Today loads
        // often, and a person's marks are one fetch each.
        heldLines = try journal.heldTempoLines(
            for: person, in: DateInterval(start: .distantPast, end: now),
            inARow: rules.cleanToPass, calendar: calendar)
    }

    /// Accepts or declines a reviewer's suggestion.
    func answer(_ suggestion: ReportSuggestion, accept: Bool, for person: Person?) {
        guard let journal, let person else { return }
        let suggestionID = suggestion.id
        problems.attempt(.notSaved("your answer to the suggestion", of: suggestionID)) { [self] in
            if accept {
                try journal.accept(suggestion, for: person)
            } else {
                try journal.decline(suggestion)
            }
            refreshIfShowing(person)
        }
    }
}

/// Work done for someone, which Try Again can redo after Today moved on.
extension TodayModel {
    /// Reads `person`'s day again after work for them, while Today shows
    /// them still.
    func refreshIfShowing(_ person: Person) {
        if shown.shows(person) { refresh(for: person) }
    }
}

extension TodayModel {
    /// The chosen song's section held a tempo step or more ahead of the
    /// whole song, with the tempo to try the song at, never past the full
    /// speed it has in `songs`: section work the song's flat line would
    /// hide.
    func sectionAhead(songs: [Song]) -> SectionAhead? {
        guard let songPath else { return nil }
        let fullSpeed = songs.first { $0.relativePath == songPath }?.info.fullSpeedBPM
        return heldLines?.sectionAhead(ofSong: songPath, by: rules.tempoUp, fullSpeedBPM: fullSpeed)
    }
}

/// The chosen song: whether it was played earlier today, and whether it
/// has gone its last practice days without getting better.
extension TodayModel {
    /// Works out whether the chosen song was played earlier today and
    /// whether it is stuck; not, when its practice can't be read.
    private func checkProgress() {
        guard let journal, let person = shown.person, let songPath else {
            isSongStuck = false
            stuckTempo = nil
            if songToday != .notYetPlayed { songToday = .notYetPlayed }
            return
        }
        var today = SessionPlan.SongToday.notYetPlayed
        problems.attempt(.notRead("whether you played this song earlier today")) { [self] in
            let played = try journal.hasPlayedColdRun(
                ofSong: songPath, for: person, onDayOf: .now, calendar: calendar)
            if played { today = .playedEarlier }
        }
        // Unread, the song is planned as new today: heard first again.
        if songToday != today { songToday = today }
        let read = problems.attempt(.notRead("your recent practice with this song")) { [self] in
            guard shown.shows(person), self.songPath == songPath else { return }
            try checkProgress(of: songPath, for: person, in: journal, now: .now)
        }
        if !read {
            isSongStuck = false
            stuckTempo = nil
        }
    }

    /// Works out whether `songPath` is stuck: each recent practice day
    /// with it, oldest first, and whether a song step passed that day.
    private func checkProgress(
        of songPath: String, for person: Person, in journal: Journal, now: Date
    ) throws {
        guard let start = calendar.date(byAdding: .day, value: -90, to: now) else {
            isSongStuck = false
            return
        }
        let sessions = try journal.sessions(for: person, in: DateInterval(start: start, end: now))
        let days = Dictionary(
            grouping: sessions.filter { $0.songPath == songPath },
            by: { calendar.startOfDay(for: $0.startedAt) })
        let order = days.keys.sorted()
        // The design's rule is by tempo, the whole song's or a section's
        // played alone; with no tempo recorded, by passes.
        let byDay = Dictionary(
            grouping: try journal.stretches(in: order.flatMap { days[$0] ?? [] }),
            by: { calendar.startOfDay(for: $0.step.session?.startedAt ?? .distantPast) })
        let covered = order.map { byDay[$0] ?? [] }
        let best = { (coverage: RepCoverage) in
            covered.map { groups in
                groups.filter { $0.coverage == coverage }.flatMap(\.reps).filter(\.isClean)
                    .compactMap(\.tempoBPM).max()
            }
        }
        var sections: [String: String] = [:]
        for group in covered.joined() {
            if case .section(let id, let name) = group.coverage { sections[id] = name }
        }
        let passedByDay = order.map { day in
            (days[day] ?? []).contains { session in
                session.orderedSteps.contains { step in
                    PracticeProgress.passed(
                        step.orderedReps.filter { !$0.isColdRun }.map(\.isClean), rules: rules)
                }
            }
        }
        let verdict = PracticeProgress.tempo(
            wholeSongByDay: best(.wholeSong),
            sectionsByDay: sections.reduce(into: [:]) { byID, section in
                byID[section.key] = best(.section(id: section.key, name: section.value))
            },
            rules: rules)
        stuckTempo = nil
        switch verdict {
        case .notMoving(let bpm, let section):
            stuckTempo = StuckTempo(
                bpm: bpm,
                section: section.map { StuckTempo.Section(id: $0, name: sections[$0] ?? "") })
            isSongStuck = true
        case .moving: isSongStuck = false
        case .unknown:
            isSongStuck = PracticeProgress.isStuck(passedByDay: passedByDay, rules: rules)
        }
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
            return switch todayTotals.minutes {
            case 0: nil
            case 1: "You've practiced 1 minute today."
            case let minutes: "You've practiced \(minutes) minutes today."
            }
        }
    }

    /// How the day past an hour and a half is planned: as two sittings,
    /// the default, or as one; nil for a day that fits in one, or its
    /// second sitting. Setting it plans the day that way.
    var daySittings: DaySittings? {
        get {
            guard let minutes, SessionPlan.sittings(of: minutes).count > 1 else { return nil }
            return switch sitting {
            case .first: .two
            case .whole: .one
            case .second: nil
            }
        }
        set {
            guard let newValue, daySittings != nil else { return }
            sitting = newValue == .one ? .whole : .first
        }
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
        guard let minutes, let person = shown.person else { return }
        guard let next = sitting.afterStarting(dayOf: minutes) else {
            secondSittings.forget(person.id)
            sitting = .first
            length = .unchosen
            return
        }
        if case .second(let day) = next {
            // The day it starts on, even with Today open since before midnight.
            secondSittings.keep(day, for: person.id, on: calendar.startOfDay(for: .now))
        }
        sitting = next
    }

    /// The session just ended was a false start: after a long day's first
    /// sitting, no second waits, and the day is planned afresh.
    func sessionWasFalseStart() {
        if case .second = sitting { leaveSecondSitting() }
    }

    /// Takes up the second sitting `person` has waiting today, if any.
    private func restoreSitting(for person: Person) {
        if let day = secondSittings.dayMinutes(for: person.id, on: today) {
            if sitting != .second(ofDay: day) { sitting = .second(ofDay: day) }
            if length.minutes != day { length = .other(day) }
        } else if case .second = sitting {
            sitting = .first
        }
    }

    /// Plans the day afresh rather than its second sitting.
    private func leaveSecondSitting() {
        sitting = .first
        if let person = shown.person { secondSittings.forget(person.id) }
    }
}

/// How a long day is planned, chosen under its plan.
enum DaySittings: Hashable, CaseIterable {
    /// Two sittings with a long break between, the default.
    case two
    /// All of it in one sitting.
    case one

    /// Its segment: "Two Sittings".
    var label: String {
        switch self {
        case .two: "Two Sittings"
        case .one: "One Sitting"
        }
    }

    /// The other way, for the menu's command.
    var other: Self { self == .two ? .one : .two }
}

/// Today's lesson day, for Session › Mark Today as a Lesson Day.
extension TodayModel {
    /// Whether today is one of the person's lesson days.
    var isLessonToday: Bool { lessonDays.contains(today) }

    /// Marks today as a lesson day, or unmarks it, as the journal has it
    /// now, even with Today open since before midnight; the week shows it.
    func toggleLessonToday() {
        guard let journal, let person = shown.person else { return }
        let day = calendar.startOfDay(for: .now)
        problems.attempt(.notSaved("the lesson day", of: day)) { [self] in
            let isLesson = try journal.lesson(on: day, for: person, calendar: calendar) == nil
            try journal.setLessonDay(isLesson, on: day, for: person, calendar: calendar)
            refreshIfShowing(person)
        }
    }
}

/// The song's own scale, offered beside the path.
extension TodayModel {
    /// Reads the scale of the song to work on, among `songs`, again.
    func readSongScale(in songs: [Song]) {
        let song = songPath.flatMap { path in songs.first { $0.relativePath == path } }
        songScale = song.flatMap { SongScale(of: $0, passed: scalesPassed) }
    }
}

/// What the song's scale is read from: the song to work on, and the scales
/// passed, which choose the shape it starts in.
struct SongScaleSource: Equatable {
    let path: String?
    let passed: Set<String>
}

/// The clean tempo a stuck song hasn't got past: the whole song's, or a
/// section's played on its own.
struct StuckTempo: Equatable {
    /// A section of the song, by its id and its name.
    struct Section: Equatable {
        let id: String
        let name: String
    }

    let bpm: Int
    /// The section stuck, nil for the whole song.
    let section: Section?
}
