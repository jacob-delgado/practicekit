import Foundation
import Journal
import Library
import Observation
import Practice
import SongTempo

/// The window's guided session, from Start to the summary's close: one per
/// window, so the session's clock, chime, menu and summary work on every
/// screen, not only while its own screen shows. Nil is the only idle; every
/// other mode is the session's run (``SessionRun/State``).
@MainActor
@Observable
final class SessionFlow {
    /// The window's journal, which a session is kept in; nil when the
    /// library's couldn't open.
    private let journal: Journal?
    /// What corrects a song's tempo, as a session's runs find it.
    private let corrector: TempoCorrector
    /// The session, from Start until its summary closes.
    private(set) var session: SessionModel?
    /// Why the last Start failed, as a sentence; nil once it's seen.
    var problem: String?
    /// Where the person came to plan the session from, which is where they
    /// return when it's over: Today, or Play or a song's player when they
    /// came from there.
    private(set) var origin = SidebarItem.today

    /// No session yet, in the window whose library keeps `journal`, its
    /// songs' tempos corrected by `corrector`.
    init(journal: Journal?, corrector: TempoCorrector) {
        self.journal = journal
        self.corrector = corrector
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
    /// `songs`, its steps telling `stepClick`: starting is approving it. A
    /// plan left showing past the hour after tuning, as suggested, is
    /// suggested again first, so it opens by tuning.
    func start(person: Person?, today: TodayModel, songs: [Song], stepClick: any StepClick) {
        today.replan()
        guard let journal, let person, let draft = today.draft else {
            problem = "Choose who's practicing, what to work on and how long, then start."
            return
        }
        do {
            let plan = try draft.approve()
            session = try SessionModel(
                journal: journal, problems: today.problems.library, corrector: corrector,
                person: person,
                plan: plan,
                songPath: today.songPath,
                songName: songs.first { $0.relativePath == today.songPath }?.name,
                details: today.details(of: plan, songs: songs),
                targets: today.targets(songs: songs),
                rules: today.rules,
                playableSongPaths: Set(songs.filter(\.isPlayable).map(\.relativePath)),
                stepClick: stepClick)
            today.sittingStarted()
            problem = nil
        } catch SessionPlan.Failure.tooShort(let minimum) {
            problem = "A session is at least \(minimum) minutes."
        } catch {
            problem = "The session couldn't be saved to the journal, so it didn't start. Try again."
        }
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
    /// `minutes` on `song` with `drills`. When it can't start, ``problem``
    /// says why.
    static func preview(
        _ library: PreviewLibrary, minutes: Int = 15, song: Song?,
        drills: [Drill.Slot] = [.warmUp]
    ) -> SessionFlow {
        let today = TodayModel.preview(
            library, length: .preset(minutes), song: song, drills: drills)
        let flow = SessionFlow(
            journal: library.journal, corrector: TempoCorrector(journal: library.journal))
        flow.start(
            person: library.person, today: today, songs: PreviewLibrary.songs,
            stepClick: MetronomeModel(offline: true))
        return flow
    }
}
