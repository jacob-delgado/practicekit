import Foundation
import Observation
import PracticeVocabulary
import Theory

/// Where a ``PreferencesModel`` says a read or a write that failed, for
/// the person whose it was: the app's banner, with Try Again.
@MainActor
public protocol PreferencesProblems {
    /// Runs `write`, which keeps a change of `person`'s `field`; one that
    /// throws is said, for Try Again to run again, until a later change of
    /// the same field is kept, so Try Again never undoes it.
    func attempt(
        saving field: PartialKeyPath<Person.Preferences>, of person: Person,
        _ write: @escaping @MainActor () throws -> Void)
    /// Reads `person`'s preferences with `read`; nil, and said, when it
    /// throws, Try Again calling `readAgain`.
    func read(
        of person: Person, readAgain: @escaping @MainActor () -> Void,
        _ read: @MainActor () throws -> Person.Preferences
    ) -> Person.Preferences?
}

/// The preferences of whoever practices, one model for the app: it
/// follows each switch of who's practicing, reading the one chosen's,
/// and keeps a change as its field alone, so two windows changing two
/// fields keep both. A slider's change is kept once it rests, half a
/// second on, or as the switch saves, for the person who moved it; every
/// other change at once. Each preference is a property of its own, so a
/// change redraws only what reads it. While no journal is bound it keeps
/// showing what it last read, and changes nothing (``canChange``); a
/// journal bound for no one, or someone whose read failed, shows the
/// defaults, never the last person's.
@MainActor
@Observable
public final class PreferencesModel: PersonSwitchParticipant {
    /// Light, dark, or as the Mac is.
    public private(set) var appearance = Person.Preferences().appearance
    /// The input of the Mac's sound input that hears the guitar.
    public private(set) var guitarInput = Person.Preferences().guitarInput
    /// Whether a session chimes when a step's time is up.
    public private(set) var playsStepChime = Person.Preferences().playsStepChime
    /// Whether a long session plans a break.
    public private(set) var plansBreaks = Person.Preferences().plansBreaks
    /// Whether the first window opens on the tuner.
    public private(set) var opensOnTuner = Person.Preferences().opensOnTuner
    /// The song's volume against the guitar, 0 to 1.
    public private(set) var songVolume = Person.Preferences().songVolume
    /// Whether a loop plays a bar of clicks before it starts again.
    public private(set) var loopLeadInBar = Person.Preferences().loopLeadInBar
    /// Seconds of rest before a loop starts again.
    public private(set) var loopRestSeconds = Person.Preferences().loopRestSeconds
    /// Whether Play's looper is open.
    public private(set) var showsLooper = Person.Preferences().showsLooper
    /// Whether Play's knobs are drawn as sliders.
    public private(set) var rigControlsAsSliders = Person.Preferences().rigControlsAsSliders
    /// The pitch of A the app tunes to, in hertz.
    public private(set) var pitchOfAHertz = Person.Preferences().pitchOfAHertz
    /// Whether the Journal page shows what its block's weeks show.
    public private(set) var showsBlockKey = Person.Preferences().showsBlockKey
    /// The Theory chapter Learn opens on; nil for the one their path is in.
    public private(set) var theoryView = Person.Preferences().theoryView
    /// Whether a change can be kept: a journal is bound and someone
    /// practices. Whatever sets a preference is unavailable otherwise.
    public var canChange: Bool { binding.canChange }
    /// Which journal the preferences are read from and kept in, and
    /// whose they are.
    private(set) var binding = SettingsBinding<any PreferencesProblems>.unbound

    /// The preferences a slider sets, kept once it rests.
    private static let keptOnceAtRest: Set<PartialKeyPath<Person.Preferences>> = [
        \.songVolume, \.loopRestSeconds, \.pitchOfAHertz,
    ]

    @ObservationIgnored private let overrides: @MainActor (inout Person.Preferences) -> Void
    @ObservationIgnored private let restingTime: Duration
    /// The writes waiting for a slider to rest, a field each, each holding
    /// the person and the journal it was moved for.
    @ObservationIgnored private var waiting: [PartialKeyPath<Person.Preferences>: Write] = [:]
    @ObservationIgnored private var restTimer: Task<Void, Never>?

    private typealias Write = @MainActor () -> Void

    /// A model showing the defaults until a journal is bound and someone
    /// is chosen, every read passed through `overrides` (a UI test's
    /// launch arguments), a slider's change kept `restingTime` after its
    /// last move.
    public init(
        restingTime: Duration = .milliseconds(500),
        overriding overrides: @escaping @MainActor (inout Person.Preferences) -> Void = { _ in }
    ) {
        self.overrides = overrides
        self.restingTime = restingTime
        show(defaults)
    }

    /// The preferences shown, as one value.
    public var preferences: Person.Preferences {
        var preferences = Person.Preferences()
        preferences.appearance = appearance
        preferences.guitarInput = guitarInput
        preferences.playsStepChime = playsStepChime
        preferences.plansBreaks = plansBreaks
        preferences.opensOnTuner = opensOnTuner
        preferences.songVolume = songVolume
        preferences.loopLeadInBar = loopLeadInBar
        preferences.loopRestSeconds = loopRestSeconds
        preferences.showsLooper = showsLooper
        preferences.rigControlsAsSliders = rigControlsAsSliders
        preferences.pitchOfAHertz = pitchOfAHertz
        preferences.showsBlockKey = showsBlockKey
        preferences.theoryView = theoryView
        return preferences
    }

    /// Reads and writes through `journal` from now on, saying what fails
    /// in `problems`, until ``unbind()``: it shows the defaults, and reads,
    /// and can change, once the journal's switch builds for someone
    /// (``take(_:toward:)``).
    public func bind(to journal: Journal, problems: some PreferencesProblems) {
        binding = .bound(journal, problems)
        show(defaults)
    }

    /// Lets the journal go, as it closes: a slider's change still moving
    /// is let go with it, and what was read stays shown.
    public func unbind() {
        restTimer?.cancel()
        waiting = [:]
        binding = .unbound
    }

    /// Shows `value` as the field `field` of the person practicing's
    /// preferences, and keeps it as that field alone: a slider's once it
    /// rests, any other at once. Does nothing while it can't change
    /// (``canChange``), as whatever calls it is unavailable then.
    public func set<Value>(
        _ field: WritableKeyPath<Person.Preferences, Value> & Sendable, to value: Value
    ) {
        guard case .practicing(let person, let journal, let problems) = binding else { return }
        var changed = preferences
        changed[keyPath: field] = value
        show(changed)
        let write: Write = {
            problems.attempt(saving: field, of: person) {
                try journal.updatePreferences(of: person, at: .now) {
                    $0[keyPath: field] = value
                }
            }
        }
        if Self.keptOnceAtRest.contains(field) {
            waiting[field] = write
            restAgain()
        } else {
            write()
        }
    }

    /// Keeps every slider's change still moving now, for the person who
    /// moved it: at Quit, and before the journal is opened afresh.
    public func saveNow() {
        restTimer?.cancel()
        let writes = waiting.values
        waiting = [:]
        for write in writes { write() }
    }

    /// Saves a slider's change still moving as the switch saves, for the
    /// person who moved it, and reads the one chosen's as it builds.
    public func take(_ stage: PersonSwitch.Stage, toward person: Person?) {
        switch stage {
        case .stopping, .closing: break
        case .saving: saveNow()
        case .building: read(for: person)
        }
    }

    /// Shows the preferences of `person`, or the defaults for no one, or
    /// for someone whose read failed; while no journal is bound, what is
    /// shown stays.
    private func read(for person: Person?) {
        binding = binding.building(toward: person)
        if case .unbound = binding { return }
        show(readPreferences() ?? defaults)
    }

    /// Reads the person practicing's preferences, through the overrides;
    /// nil when no one practices, or the read failed, which is said, for
    /// Try Again to read them again.
    private func readPreferences() -> Person.Preferences? {
        guard case .practicing(let person, let journal, let problems) = binding else { return nil }
        let read = problems.read(
            of: person, readAgain: { [weak self] in self?.readAgain() },
            { try journal.preferences(of: person) })
        guard var read else { return nil }
        overrides(&read)
        return read
    }

    /// Try Again's read: shows what it reads, and leaves what is shown
    /// when it fails again.
    private func readAgain() {
        if let read = readPreferences() { show(read) }
    }

    /// The defaults, through the overrides.
    private var defaults: Person.Preferences {
        var defaults = Person.Preferences()
        overrides(&defaults)
        return defaults
    }

    /// Starts the wait for the sliders to rest afresh.
    private func restAgain() {
        restTimer?.cancel()
        restTimer = Task { [weak self, restingTime] in
            try? await Task.sleep(for: restingTime)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    /// Shows `preferences`, each property set only where it changed, so
    /// only what reads that one is redrawn.
    private func show(_ preferences: Person.Preferences) {
        update(\.appearance, to: preferences.appearance)
        update(\.guitarInput, to: preferences.guitarInput)
        update(\.playsStepChime, to: preferences.playsStepChime)
        update(\.plansBreaks, to: preferences.plansBreaks)
        update(\.opensOnTuner, to: preferences.opensOnTuner)
        update(\.songVolume, to: preferences.songVolume)
        update(\.loopLeadInBar, to: preferences.loopLeadInBar)
        update(\.loopRestSeconds, to: preferences.loopRestSeconds)
        update(\.showsLooper, to: preferences.showsLooper)
        update(\.rigControlsAsSliders, to: preferences.rigControlsAsSliders)
        update(\.pitchOfAHertz, to: preferences.pitchOfAHertz)
        update(\.showsBlockKey, to: preferences.showsBlockKey)
        update(\.theoryView, to: preferences.theoryView)
    }

    private func update<Value: Equatable>(
        _ property: ReferenceWritableKeyPath<PreferencesModel, Value>, to value: Value
    ) {
        if self[keyPath: property] != value { self[keyPath: property] = value }
    }
}
