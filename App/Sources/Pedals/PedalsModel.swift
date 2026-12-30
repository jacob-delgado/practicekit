import AppKit
import Controllers
import Foundation
import Journal
import Library
import Observation
import PracticeVocabulary

/// Pedals and controllers for the whole app: which press does what, for
/// the person practicing, kept in the journal bound to it, learning a new
/// one, and sending each action to the window in front. MIDI pedals send
/// presses; page-turner pedals type keys, which can be learned the same
/// way.
@MainActor
@Observable
final class PedalsModel {
    private(set) var map = ControllerMap()
    /// The action waiting for its pedal to be pressed, while assigning.
    private(set) var learning: ControlAction?
    /// Why the last Assign… stopped without a pedal, and for which action,
    /// to show in that action's row: a footer under 15 rows was out of
    /// sight.
    private(set) var learnProblem: LearnProblem?
    private(set) var isAvailable = false
    /// Which journal the pedals are kept in, with its library's problems,
    /// and whose they are.
    private var binding = SettingsBinding<LibraryProblems>.unbound
    /// Whether a pedal can be assigned or cleared: only with a journal to
    /// keep it in, and someone practicing.
    var canAssign: Bool { binding.canChange }
    /// Everyone else's pedals, to say whose a press is that does nothing
    /// for the person practicing.
    @ObservationIgnored private var others = OthersPedals.none
    /// Whether such a press was said since this person was chosen: said
    /// once, however often the pedal is pressed.
    @ObservationIgnored private var hasSaidWhosePedalItIs = false
    @ObservationIgnored private let listener = MIDIListener()
    @ObservationIgnored private var keyMonitor: Any?
    @ObservationIgnored private var learnTimeout: Task<Void, Never>?

    /// How long Assign… waits for a pedal before saying nothing came.
    /// Under UI test, long enough for a slow runner's next key (2.3 s seen
    /// on CI), short enough that waiting for nothing stays quick.
    static var learnSeconds: Double {
        #if DEBUG
            if UITestLibrary.isActive { return 6 }
        #endif
        return 10
    }

    /// No pedals, until a journal is bound and someone practices.
    init() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handle(event) ? nil : event
        }
    }

    isolated deinit {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
    }

    /// Starts listening; MIDI is not used until Settings or a pedal asks.
    func start() {
        listener.onPress = { [weak self] in self?.pressed($0) }
        isAvailable = listener.start()
    }

    /// The connected MIDI devices, each with when it last sent a press.
    var devices: [(name: String, status: String)] {
        listener.sourceNames.map { ($0, DeviceStatus.text(lastPress: listener.lastPress[$0])) }
    }

    /// Switches to `person`'s pedals, read afresh even for the same
    /// person, as the journal may be another; MIDI starts if any of them,
    /// or anyone else's, is a MIDI pedal, so it plays, or says whose it
    /// is, before Settings or Play is opened.
    func use(person: Person?) {
        binding = binding.building(toward: person)
        cancelLearning()
        // The pedal that sent nothing was the last person's.
        learnProblem = nil
        hasSaidWhosePedalItIs = false
        reload()
        if !map.actions.isEmpty || others.hasMIDIPedals { start() }
    }

    /// What `action` answers to, as Settings shows it: "CC 64, channel 1",
    /// or a key named as the keyboard layout reads it, "Page Down"; nil
    /// when nothing does.
    func assignment(for action: ControlAction) -> String? {
        map.trigger(for: action)?.name ?? map.key(for: action).map { KeyNames.name(of: $0.keyCode) }
    }

    /// Waits for the next press or key and makes it do `action`, for at
    /// most ``learnSeconds``.
    func learn(_ action: ControlAction) {
        start()
        learning = action
        learnProblem = nil
        learnTimeout?.cancel()
        learnTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.learnSeconds))
            guard !Task.isCancelled, let self, self.learning == action else { return }
            self.learning = nil
            let problem = LearnProblem(
                action: action,
                words:
                    "Nothing came from a pedal. A MIDI pedal may need setting to send MIDI; a page turner should be on and paired."
            )
            self.learnProblem = problem
            AccessibilityNotification.Announcement(problem.words).post()
        }
    }

    func cancelLearning() {
        learnTimeout?.cancel()
        learning = nil
    }

    func clear(_ action: ControlAction) {
        keep(action) { journal, person in try journal.unassign(action, for: person) }
    }

    /// A MIDI press: assigned while learning, otherwise sent to the window.
    func pressed(_ trigger: MIDITrigger) {
        if let action = learning {
            finishLearning()
            keep(action) { journal, person in try journal.assign(trigger, to: action, for: person) }
        } else if let action = map.action(for: trigger) {
            send(action)
        } else {
            sayWhosePedal(.midi(trigger))
        }
    }

    /// A key: learned while assigning; a mapped one does its action unless
    /// the person is typing in a field, once however long it is held.
    /// Returns whether it was used.
    private func handle(_ event: NSEvent) -> Bool {
        if let action = learning {
            if event.keyCode == 53 {  // Escape cancels
                cancelLearning()
            } else {
                let key = KeyTrigger(keyCode: event.keyCode)
                finishLearning()
                keep(action) { journal, person in try journal.assign(key, to: action, for: person) }
            }
            return true
        }
        let key = KeyTrigger(keyCode: event.keyCode)
        guard !TextFieldTyping.isTypingNow else { return false }
        guard let action = map.action(for: key) else {
            // A page turner sends plain keys; one with ⌘, ⌥ or ⌃ is the
            // keyboard's, a shortcut.
            if event.modifierFlags.isDisjoint(with: [.command, .option, .control]) {
                sayWhosePedal(.key(key))
            }
            return false
        }
        // A held pedal is one press, as a session counts only a press: its
        // key's repeats, ten a second, would answer card after card, or
        // play and pause over and over. Taken, so they reach no menu.
        guard !event.isARepeat else { return true }
        send(action)
        return true
    }

    /// Says, once for the person practicing, whose pedal `press` is, as
    /// it does nothing for them, and where to choose what it does for
    /// them: a pedal someone else set up is otherwise silent. Nothing for
    /// a press no one else set up. The note is theirs, so choosing
    /// someone else takes it back. Everyone else's pedals are read again
    /// as it is said, so it never names someone removed, or by the name
    /// they had, since they were read.
    private func sayWhosePedal(_ press: UnusedPress) {
        guard !hasSaidWhosePedalItIs, !press.owners(in: others).isEmpty else { return }
        readOthers()
        let owners = press.owners(in: others)
        guard !owners.isEmpty, case .practicing(let person, _, let problems) = binding
        else { return }
        hasSaidWhosePedalItIs = true
        let name = person.name
        problems.owned(by: LibraryProblems.Owner(person)).tell(
            press.whose(owners, notFor: name)
                + " Choose what it does for \(name) in Settings › Pedals.")
    }

    private func finishLearning() {
        learnTimeout?.cancel()
        learning = nil
    }

    private func send(_ action: ControlAction) {
        NotificationCenter.default.post(name: .controlAction, object: action.rawValue)
    }

    /// Writes `change` to the person practicing's pedals for `action`,
    /// then reads them back, so the map shows what the journal keeps
    /// whether or not the write was saved.
    private func keep(
        _ action: ControlAction, _ change: @escaping @MainActor (Journal, Person) throws -> Void
    ) {
        guard case .practicing(let person, let journal, let problems) = binding else { return }
        let pedal = PedalOf(person: person.id, action: action)
        problems.owned(by: LibraryProblems.Owner(person)).attempt(
            .notSaved("your pedal for \(action.title)", of: pedal)
        ) { try change(journal, person) }
        reload()
    }

    /// Reads the person practicing's pedals, and everyone else's; none
    /// while no journal is bound or nobody practices. Ones that can't be
    /// read are said, with Try Again, and leave no pedal doing anything
    /// meanwhile.
    private func reload() {
        guard case .practicing(let person, let journal, let problems) = binding else {
            map = ControllerMap()
            others = .none
            return
        }
        let read = problems.owned(by: LibraryProblems.Owner(person)).read(
            .notRead("your pedals"), readAgain: { [weak self] in self?.reload() },
            {
                (
                    theirs: try journal.pedals(of: person),
                    others: try journal.othersPedals(besides: person)
                )
            })
        map = read?.theirs ?? ControllerMap()
        others = read?.others ?? .none
    }

    /// Reads everyone else's pedals again: none while nobody practices,
    /// or when they can't be read, which is said, with Try Again.
    private func readOthers() {
        guard case .practicing(let person, let journal, let problems) = binding else {
            others = .none
            return
        }
        let read = problems.owned(by: LibraryProblems.Owner(person)).read(
            .notRead("your pedals"), readAgain: { [weak self] in self?.reload() },
            { try journal.othersPedals(besides: person) })
        others = read ?? .none
    }

    /// One of a person's pedals, as a failed save names it, so a later
    /// save of the same action replaces it.
    private struct PedalOf: Hashable {
        let person: UUID
        let action: ControlAction
    }
}

/// A press that does nothing for the person practicing: a MIDI pedal's,
/// or a key, which may be a page turner's.
private enum UnusedPress {
    case midi(MIDITrigger)
    case key(KeyTrigger)

    /// Who else set it up, by name.
    func owners(in others: OthersPedals) -> [String] {
        switch self {
        case .midi(let trigger): others.owners(of: trigger)
        case .key(let key): others.owners(of: key)
        }
    }

    /// Whose pedal it is, `owners`', not `name`'s: "That pedal is Ana's,
    /// not Sam's.", or, for a key, named as the keyboard layout reads it
    /// and said to be a pedal, as a keyboard's own key can't be told from
    /// a page turner's, "Page Down is Ana's pedal, not Sam's."
    func whose(_ owners: [String], notFor name: String) -> String {
        let theirs = owners.map { "\($0)'s" }.formatted(.list(type: .and))
        return switch self {
        case .midi: "That pedal is \(theirs), not \(name)'s."
        case .key(let key): "\(KeyNames.name(of: key.keyCode)) is \(theirs) pedal, not \(name)'s."
        }
    }
}

extension Notification.Name {
    /// A pedal asked for a ``ControlAction`` (its raw value is the object).
    static let controlAction = Notification.Name("PracticeKitControlAction")
}

/// Why an Assign… stopped without a pedal.
struct LearnProblem {
    /// The action it was for, whose row says so.
    let action: ControlAction
    let words: String
}

/// Each person has their own pedals: a switch to someone else stops
/// teaching one and moves to theirs.
extension PedalsModel: PersonSwitchParticipant {
    func take(_ stage: PersonSwitch.Stage, toward person: Person?) {
        switch stage {
        case .stopping, .saving: break
        case .closing: cancelLearning()
        case .building: use(person: person)
        }
    }
}

/// The pedals are kept in each journal as it opens, and in none while
/// it is closed.
extension PedalsModel: JournalBound {
    func bind(to journal: Journal, problems: LibraryProblems) {
        binding = .bound(journal, problems)
        reload()
    }

    func unbind() {
        binding = .unbound
        use(person: nil)
    }
}
