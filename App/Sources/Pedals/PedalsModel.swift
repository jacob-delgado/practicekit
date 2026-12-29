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
    /// Whose pedals these are; nil before a person is known.
    private(set) var person: Person?
    /// Whether a pedal can be assigned or cleared: only with a journal to
    /// keep it in, and someone practicing.
    private(set) var canAssign = false
    @ObservationIgnored private let listener = MIDIListener()
    /// The journal the pedals are kept in, and its library's problems,
    /// while one is open.
    @ObservationIgnored private var bound: (journal: Journal, problems: LibraryProblems)?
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
    /// person, as the journal may be another; MIDI starts if any of them
    /// is a MIDI pedal, so it plays before Settings or Play is opened.
    func use(person: Person?) {
        self.person = person
        cancelLearning()
        // The pedal that sent nothing was the last person's.
        learnProblem = nil
        reload()
        if !map.actions.isEmpty { start() }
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
        }
    }

    /// A key: learned while assigning; a mapped one does its action unless
    /// the person is typing in a field. Returns whether it was used.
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
        guard let action = map.action(for: key), !TextFieldTyping.isTypingNow else { return false }
        send(action)
        return true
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
        guard let bound, let person else { return }
        let pedal = PedalOf(person: person.id, action: action)
        bound.problems.owned(by: LibraryProblems.Owner(person)).attempt(
            .notSaved("your pedal for \(action.title)", of: pedal)
        ) { try change(bound.journal, person) }
        reload()
    }

    /// Reads the person practicing's pedals; none while no journal is
    /// bound or nobody practices. One that can't be read is said, with Try
    /// Again, and leaves no pedal doing anything meanwhile.
    private func reload() {
        canAssign = bound != nil && person != nil
        guard let bound, let person else {
            map = ControllerMap()
            return
        }
        map =
            bound.problems.owned(by: LibraryProblems.Owner(person)).read(
                .notRead("your pedals"), readAgain: { [weak self] in self?.reload() },
                { try bound.journal.pedals(of: person) }) ?? ControllerMap()
    }

    /// One of a person's pedals, as a failed save names it, so a later
    /// save of the same action replaces it.
    private struct PedalOf: Hashable {
        let person: UUID
        let action: ControlAction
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
        bound = (journal, problems)
    }

    func unbind() {
        bound = nil
        use(person: nil)
    }
}
