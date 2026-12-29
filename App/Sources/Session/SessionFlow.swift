import Foundation
import Journal
import Library
import Observation
import Practice

/// The window's guided session, from Start to the summary's close: one per
/// window, so the session's clock, chime, menu and summary work on every
/// screen, not only while its own screen shows. Nil is the only idle; every
/// other mode is the session's run (``SessionRun/State``).
@MainActor
@Observable
final class SessionFlow {
    /// The window's journal, which a session is kept in; nil when the
    /// library's couldn't open.
    private let journal: Journal
    /// The preferences of whoever practices, whose chime a session rings.
    private let preferences: PreferencesModel
    /// The session, from Start until its summary closes.
    private(set) var session: SessionModel?
    /// Why the last Start failed, as a sentence; nil once it's seen.
    var problem: String?
    /// Where the person came to plan the session from, which is where they
    /// return when it's over: Today, or Play or a song's player when they
    /// came from there.
    private(set) var origin = SidebarItem.today

    /// No session yet, in the window whose library keeps `journal`, its
    /// steps' chime as `preferences` say.
    init(journal: Journal, preferences: PreferencesModel) {
        self.journal = journal
        self.preferences = preferences
    }

    /// The person is going to plan a session, from `row`.
    func plan(from row: SidebarItem?) {
        guard session == nil else { return }
        origin = row ?? .today
    }

    /// The person left Today without starting: a session started later
    /// comes from Today.
    func leftToday() {
        if session == nil { origin = .today }
    }

    /// Starts a session for `person` with the plan Today shows, of
    /// `songs`, its steps telling `stepClick`, at `date` (a preview's
    /// earlier, to show a summary's time): starting is approving it. A
    /// plan left showing past the hour after tuning, as suggested, is
    /// suggested again first, so it opens by tuning. A plan on a part
    /// removed in another window as it started doesn't start: Today reads
    /// the song again, and says so, for the person to see the plan and
    /// start again.
    func start(
        person: Person?, today: TodayModel, songs: [Song], stepClick: any StepClick,
        at date: Date = .now
    ) {
        today.replan()
        guard let person, let draft = today.draft else {
            problem = Self.nothingChosen
            return
        }
        do {
            let plan = try draft.approve()
            session = try SessionModel(
                journal: journal, problems: today.problems,
                person: person,
                plan: plan,
                songID: today.songID,
                songName: songs.first { $0.id == today.songID }?.name,
                details: today.details(of: plan, songs: songs),
                targets: today.targets(songs: songs),
                rules: today.rules,
                playableSongs: Set(songs.filter(\.isPlayable).map(\.id)),
                stepClick: stepClick, preferences: preferences, at: date)
            today.sittingStarted()
            problem = nil
        } catch SessionPlan.Failure.tooShort(let minimum) {
            problem = Self.tooShort(minimum)
        } catch Journal.Failure.sectionUnknown {
            // The plan's one part, removed in another window as it started.
            let removed = today.chosenPart?.name ?? "The part"
            today.readChosenPart()
            problem = Self.partRemoved(removed)
        } catch {
            problem = Self.notSaved
        }
    }

    /// Start with nobody practicing or nothing planned.
    static let nothingChosen =
        "Choose who's practicing, what to work on and how long, then click Start Session."
    /// A session that couldn't be saved as it started.
    static let notSaved =
        "The session couldn't be saved to your practice history. Click Start Session to try "
        + "again."

    /// A plan shorter than `minimum` minutes, and what to change.
    static func tooShort(_ minimum: Int) -> String {
        "A session is at least \(minimum) minutes: choose \(minimum) minutes or more, then click "
            + "Start Session."
    }

    /// A plan whose part, `removed`, went as it started: the whole song
    /// is chosen instead, and the plan follows.
    static func partRemoved(_ removed: String) -> String {
        "\(removed) was removed, so today's plan now works on the whole song. Click Start "
            + "Session to start it."
    }

    /// Whether a session is underway: started and not yet ended.
    var isUnderway: Bool { session.map { !$0.isEnded } ?? false }

    /// Ends the session, if one is underway, because the app or the window
    /// is going away; what was practiced is kept.
    func interrupt() {
        session?.interrupt()
    }

    /// Ends the session, if one is open, before the person practicing is
    /// removed, and closes it: there is no one left to rate it.
    func endForRemoval() {
        guard let session else { return }
        session.interrupt()
        self.session = nil
        origin = .today
    }

    /// Closes the ended session's summary; returns where to go back to. A
    /// false start was no sitting, so `today` plans the day afresh.
    func close(today: TodayModel) -> SidebarItem {
        if session?.isFalseStart == true { today.sessionWasFalseStart() }
        session = nil
        defer { origin = .today }
        return origin
    }

    /// Keeps the session's time each second, wherever the window is, until
    /// the session ends or the task is cancelled.
    func keepTime() async {
        while let session, !session.isEnded {
            session.tick()
            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                return
            }
        }
    }
}

/// A session as previews show it.
extension SessionFlow {
    /// A session started as Today starts one, for `library`'s person:
    /// `minutes` on `song` with `drills`, `startedAt` then. When it can't
    /// start, ``problem`` says why.
    static func preview(
        _ library: PreviewLibrary, minutes: Int = 15, song: Song?,
        drills: [Drill.Slot] = [.warmUp], startedAt: Date = .now
    ) -> SessionFlow {
        let today = TodayModel.preview(
            library, length: .preset(minutes), song: song, drills: drills)
        let flow = SessionFlow(journal: library.journal, preferences: today.preferences)
        flow.start(
            person: library.person, today: today, songs: PreviewLibrary.songs,
            stepClick: MetronomeModel(offline: true), at: startedAt)
        return flow
    }
}

extension SessionModel {
    /// Shows the session as `seconds` from now, as its clock would run to
    /// without the chime a tick plays as a step's time is up: a step past
    /// its time, as previews show it.
    func showForPreview(secondsOn seconds: TimeInterval) {
        now = .now + seconds
    }
}
