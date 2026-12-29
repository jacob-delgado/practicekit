import Accessibility
import AudioEngine
import Foundation
import Journal
import Library
import Observation
import Practice
import PracticeVocabulary

/// Play: the guitar live through the person's rig, rigs A to D, and "My
/// pedal's sound" for a hardware modeler. Each person's four rigs are kept
/// in the journal, a change half a second after the last turn of a knob,
/// writing only the settings it changed.
@MainActor
@Observable
final class PlayModel {
    /// Not playing, playing, or unable to play and why: refused as it was
    /// asked to start, or stopped by itself as it played, which the bar
    /// keeps saying on every screen. One value, so it is never playing
    /// with a problem showing.
    enum State: Equatable {
        case stopped, playing
        case unavailable(InputProblem)
        case stoppedByItself(InputProblem)

        /// What keeps it from playing, refused or stopped by itself.
        var problem: InputProblem? {
            switch self {
            case .stopped, .playing: nil
            case .unavailable(let problem), .stoppedByItself(let problem): problem
            }
        }
    }

    /// What plays in the rig's engine, the looper, follows this.
    private(set) var state = State.stopped {
        didSet { if oldValue == .playing, state != .playing { stops += 1 } }
    }
    /// How many times the rig has stopped playing: counted, so the looper
    /// following it sees every stop, one started again from before it
    /// looked too.
    private(set) var stops = 0
    private(set) var rigs = Rig.starters
    var slot = 0 {
        didSet { player.rig = rigs[slot] }
    }
    var passesThrough = false {
        didSet { rewire { try $0.passThrough(passesThrough) } }
    }
    private(set) var level: Float = 0
    @ObservationIgnored private let player = RigPlayer()
    /// The rig changes waiting their half second, as theirs who made
    /// them.
    @ObservationIgnored private var waiting: WaitingRigEdits?
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    @ObservationIgnored private let journal: Journal
    @ObservationIgnored private let problems: LibraryProblems
    @ObservationIgnored private var person: Person?
    /// Free play, or playing within a session (Practice's ``PlayTiming``).
    @ObservationIgnored private var timing = PlayTiming.off
    /// The last stretch of free play, recorded when the rig stopped, until
    /// the person counts it, starts a session or plays again.
    private(set) var lastPlay: PlayTime?
    /// Under UI test: plays nothing and opens no input, so a test never
    /// waits on the microphone or hears the Mac's speakers.
    @ObservationIgnored private let offline: Bool
    /// The input the guitar is in, as the person practicing chose it,
    /// read each time the amp listens.
    @ObservationIgnored private let guitarInput: @MainActor () -> InputChannel

    /// A rig for `journal`, hearing the guitar on `guitarInput`, Input 1
    /// for a preview; `state` other than stopped shows it so with nothing
    /// started, for previews.
    init(
        journal: Journal, problems: LibraryProblems, offline: Bool = false,
        state: State = .stopped,
        guitarInput: @escaping @MainActor () -> InputChannel = { .first }
    ) {
        self.journal = journal
        self.problems = problems
        self.offline = offline
        self.guitarInput = guitarInput
        self.state = state
        player.stoppedByDeviceChange = { [weak self] in self?.devicesChanged() }
    }

    /// The rig in the chosen slot, changed knob by knob.
    var rig: Rig {
        get { rigs[slot] }
        set {
            let kept = rigs[slot]
            rigs[slot] = newValue
            player.rig = newValue
            keep(newValue, changedFrom: kept, in: slot)
        }
    }

    static let slotNames = ["A", "B", "C", "D"]

    /// Moves to the rig `offset` slots on, wrapping from D back to A (and A
    /// back to D), as a footswitch steps through them.
    func step(by offset: Int) {
        slot = ((slot + offset) % rigs.count + rigs.count) % rigs.count
    }

    /// Loads `person`'s rigs, once a change still waiting is saved as
    /// theirs who made it. Rigs that can't be read play as the starters,
    /// said with Try Again.
    func load(for person: Person?) {
        saveRigsNow()
        self.person = person
        rigs = person.flatMap(readRigs) ?? Rig.starters
        player.rig = rigs[slot]
    }

    private func readRigs(of person: Person) -> [Rig]? {
        let journal = journal
        return theirs.read(
            .notRead("your rigs"), readAgain: { [weak self] in self?.load(for: person) },
            { try journal.rigs(of: person) })
    }

    /// Switches to `person`'s rigs as who's practicing changes. The rig
    /// stops first, keeping the stretch played so far for whoever played
    /// it; the new person starts on their own rigs and time, and isn't
    /// offered the last stretch to count.
    func follow(_ person: Person?) {
        guard person?.id != self.person?.id else { return }
        stop()
        lastPlay = nil
        countedLastPlay = false
        load(for: person)
    }

    var isPlaying: Bool { state == .playing }

    /// What Play's top button switches, in its words: the amp, or with
    /// the pedal's own sound, the sound.
    var switchName: String { passesThrough ? "Sound" : "Amp" }

    /// Play's top button: "Turn Amp On", or "Turn Sound Off".
    var toggleTitle: String { "Turn \(switchName) \(isPlaying ? "Off" : "On")" }

    /// The way to start playing again after it stopped, by `title`'s
    /// button ("Turn Amp On", or "Start Looper"), for a problem's note.
    func turnOn(by title: String) -> InputProblem.TurnOn {
        .init(title: title, switchName: switchName, needsHeadphones: needsHeadphones)
    }

    /// The rate the rig's input runs at, which a looper in it records at.
    var inputSampleRate: Double { offline ? 48_000 : player.inputSampleRate }

    /// Plays `looper` in the rig's engine (not under UI test, where there is
    /// no engine), recording the guitar after the rig or dry.
    func attach(_ looper: RigLooper, wet: Bool) {
        rewire { try $0.attach(looper, wet: wet) }
    }

    func captureLooper(wet: Bool) {
        rewire { try $0.captureLooper(wet: wet) }
    }

    /// Settings chose another input: the amp, on, plays it at once, its
    /// meter and looper hearing it too; off, Turn Amp On hears it.
    func inputChannelChanged() {
        rewire { try $0.listen(on: guitarInput()) }
    }

    func detachLooper() {
        rewire { try $0.detachLooper() }
    }

    /// Rewires the rig's engine with `change`. A rig that was playing and
    /// can't start again, or whose engine refused the change, has stopped
    /// by itself. One refused while stopped is wired anew as Turn Amp On
    /// starts it, which says so if the engine still refuses.
    private func rewire(_ change: (RigPlayer) throws -> Void) {
        guard !offline else { return }
        do {
            try change(player)
        } catch {
            stoppedByItself(.inputStopped)
        }
    }

    /// The sound devices changed under the rig as it played, input or
    /// output (headphones or an audio interface plugged in or out), which
    /// stopped it: said, as Turn Amp On plays on the devices there are now.
    private func devicesChanged() {
        stoppedByItself(.devicesChanged)
    }

    /// The rig stopped playing by itself, for `problem`: said, with the
    /// button that turns it on again, and to VoiceOver, which hears only
    /// the sound stop and the note come at Play's top, out of its place;
    /// its playing recorded; the looper in it pauses.
    private func stoppedByItself(_ problem: InputProblem) {
        guard isPlaying else { return }
        state = .stoppedByItself(problem)
        AccessibilityNotification.Announcement(problem.sentence(turnOn: turnOn(by: toggleTitle)))
            .post()
        if let stretch = timing.rigStopped(at: .now) { recordPlaying(stretch) }
    }

    /// Whether the input is the Mac's microphone, so headphones are needed.
    var needsHeadphones: Bool { !offline && player.inputIsBuiltIn }

    /// Starts playing after the launch tuner's "I'm in tune, start
    /// playing", unless the input is the Mac's own microphone: through the
    /// speakers it would hear itself and howl, so Play waits, showing the
    /// headphones notice, for the person to start it.
    func startAfterTuning() {
        guard !isPlaying, !needsHeadphones else { return }
        toggle()
    }

    /// How many times the rig was asked to play and couldn't, by any
    /// button or key: counted, as a refusal can leave the state as it
    /// was, for a note that says why to take VoiceOver's focus each time.
    private(set) var startsRefused = 0

    /// How many times the bar's Amp Stopped asked Play to show why the
    /// rig stopped by itself: counted, as an event is, so each press on
    /// Play brings Play's note into sight and VoiceOver's focus to it. A
    /// press from another page opens Play, whose note already shows.
    private(set) var whyAsked = 0

    /// Asks Play to show why the rig stopped by itself.
    func askWhy() { whyAsked += 1 }

    func toggle() {
        if isPlaying {
            if !offline { player.stop() }
            state = .stopped
            if let stretch = timing.rigStopped(at: .now) { recordPlaying(stretch) }
            return
        }
        lastPlay = nil
        if let refused = InputProblem.refusedMicrophone {
            state = .unavailable(refused)
            startsRefused += 1
            return
        }
        if offline {
            begin()
            #if DEBUG
                if UITestLibrary.soundDevicesChangeAsPlayStartsAgain, stops > 0 {
                    devicesChanged()
                }
            #endif
            return
        }
        do {
            try player.listen(on: guitarInput())
            try player.start()
            begin()
        } catch {
            state = .unavailable(.noInput)
            startsRefused += 1
        }
    }

    /// Counts the last stretch of playing as practice.
    func countLastPlayAsPractice() {
        guard let lastPlay else { return }
        self.lastPlay = nil
        let journal = journal
        countedLastPlay = theirs.attempt(.notSaved("that your playing counts as practice")) {
            try journal.countAsPractice(lastPlay)
        }
    }

    /// Whether the last stretch was just counted, to say so.
    private(set) var countedLastPlay = false

    private func begin() {
        state = .playing
        timing.rigStarted(at: .now)
        countedLastPlay = false
    }

    /// Free play is playing, not practice (docs/design.md, *Play*): kept
    /// with no song, for the person to count if they want.
    /// A stretch whose save failed isn't offered to count: trying it again
    /// later saves the time without offering it over a newer stretch.
    private func recordPlaying(_ stretch: DateInterval) {
        guard let person else { return }
        var recorded: PlayTime?
        theirs.attempt(.notSaved("your time just playing")) { [journal] in
            recorded = try journal.recordPlay(
                of: nil, for: person, from: stretch.start, seconds: stretch.duration)
        }
        lastPlay = recorded
    }

    /// While a session runs, playing through the rig is part of it, not free
    /// play: the stretch so far is kept when one starts, and a new one
    /// begins when it ends.
    func sessionChanged(running: Bool) {
        if running {
            if let stretch = timing.sessionStarted(at: .now) { recordPlaying(stretch) }
        } else {
            timing.sessionEnded(at: .now)
        }
    }

    /// The rig in use, for the bar: "Rig A: Clean".
    var title: String { "Rig \(Self.slotNames[slot]): \(rigs[slot].name)" }

    /// Reads the input's level for the meter.
    func poll() {
        level = isPlaying ? player.inputLevel : 0
    }

    func stop() {
        if isPlaying { toggle() }
    }

    /// Keeps `changed`, the rig in `slot` changed from `kept`, for the
    /// person practicing, half a second after the last change, so turning
    /// a knob writes once.
    private func keep(_ changed: Rig, changedFrom kept: Rig, in slot: Int) {
        guard let person, let rigSlot = RigSlot(rawValue: slot) else { return }
        var edits = waiting?.edits ?? [:]
        edits[rigSlot, default: RigEdit(of: kept)].record(changed)
        waiting = WaitingRigEdits(person: person, edits: edits)
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.saveRigsNow()
        }
    }

    /// Saves the rig changes still waiting their half second, now, as
    /// theirs who made them: someone else is about to practice, or the
    /// app quits. Each rig writes only the settings changed in it, so a
    /// change another window saved meanwhile stays.
    func saveRigsNow() {
        pendingSave?.cancel()
        pendingSave = nil
        guard let waiting else { return }
        self.waiting = nil
        let journal = journal
        let theirs = problems.owned(by: LibraryProblems.Owner(waiting.person))
        let person = waiting.person
        for (slot, edit) in waiting.edits.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            let rig = RigOf(person: person.id, slot: slot)
            theirs.attempt(.notSaved("your rig \(slot.name)", of: rig)) {
                try journal.updateRig(in: slot, of: person, with: edit)
            }
        }
    }

    /// Rig changes made for `person`, waiting to be saved, by slot.
    private struct WaitingRigEdits {
        let person: Person
        let edits: [RigSlot: RigEdit]
    }

    /// One of a person's rigs, as a failed save names it, so a later save
    /// of the rig replaces it.
    private struct RigOf: Hashable {
        let person: UUID
        let slot: RigSlot
    }

    /// What fails for the person whose rigs and time these are stays
    /// theirs once someone else practices.
    private var theirs: PersonProblems {
        problems.owned(by: person.map(LibraryProblems.Owner.init))
    }
}
